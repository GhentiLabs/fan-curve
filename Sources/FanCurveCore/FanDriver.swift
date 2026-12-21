import Foundation

/// Runs the fans from a curve. Not thread safe: call it from one queue.
public final class FanDriver {
    private var curve: FanCurve?
    public private(set) var error: String?

    private let smc: SMCPort
    private let wait: (TimeInterval) -> Void
    private var controlling = false
    private var missed = 0
    private var recent: [Double] = []
    /// Weighted over about 25 seconds, because cores jump several degrees between readings.
    private var average: Double?
    /// The averages of the last five minutes.
    private var history: [Double] = []
    /// The temperature the fans are set for. It holds still while the average moves around near it.
    public private(set) var temperature: Double?
    private var percent = 0.0

    public init(smc: SMCPort, wait: @escaping (TimeInterval) -> Void = Thread.sleep(forTimeInterval:)) {
        self.smc = smc
        self.wait = wait
    }

    public func setCurve(_ curve: FanCurve?) {
        self.curve = curve
        tick()
    }

    /// Call every two seconds.
    public func tick() {
        guard let curve else {
            error = nil
            if controlling { release() }
            return
        }
        // Set first, so a failure part way through, or one left by a crash, still hands every fan back.
        controlling = true
        guard let hottest = Sensors.hottest(Sensors.read(smc))?.temperature else {
            missed += 1
            // Keep the speed through a short gap: handing the fans over and back makes them surge.
            if temperature != nil, missed < Sensors.patience { return }
            release()
            error = error ?? "Temperature sensors are not answering. macOS is controlling the fans."
            return
        }
        missed = 0
        do {
            let speed = nextSpeed(hottest, curve)
            for fan in 0..<(try fanCount()) { try drive(fan, percent: speed) }
            error = nil
        } catch {
            release()
            self.error = self.error ?? "The fans could not be set. macOS is controlling them. \(error.localizedDescription)"
        }
    }

    /// Hands the fans back to macOS. Sets `error` if that fails; the next tick tries again.
    public func release() {
        error = nil
        recent = []
        average = nil
        history = []
        temperature = nil
        guard controlling else { return }
        do {
            // Where there is an Ftst, clearing it is what lets macOS take over, so do it even if a fan refuses its mode.
            let modes = Result { for fan in 0..<(try fanCount()) { try writeRetrying("F\(fan)Md", [0], attempts: 10) } }
            if try unlocked() != nil { try writeRetrying("Ftst", [0], attempts: 10) }
            try modes.get()
            controlling = false
        } catch {
            self.error = "The fans could not be returned to macOS. Restart your Mac. \(error.localizedDescription)"
        }
    }

    /// Speeds up as soon as the average climbs, and slows down only once five minutes have not needed the speed,
    /// so work that comes and goes gets one steady speed.
    private func nextSpeed(_ hottest: Double, _ curve: FanCurve) -> Double {
        let limit = Double(FanCurve.fullSpeedTemperature)
        recent = (recent + [hottest]).suffix(3)
        let isTooHot = recent.reduce(0, +) / Double(recent.count) >= limit
        let average = average.map { $0 + (hottest - $0) * 0.08 } ?? hottest
        self.average = average
        history = (history + [isTooHot ? max(average, limit) : average]).suffix(150)

        guard let held = temperature, !isTooHot else {
            temperature = history.last
            percent = curve.speed(at: temperature ?? limit)
            return percent
        }
        let peak = history.max() ?? average
        if average >= held + 2 {
            temperature = average
        } else if peak <= held - 4 {
            temperature = peak
        }
        percent = min(max(curve.speed(at: temperature ?? limit), percent - 1), percent + 4)
        return percent
    }

    private func fanCount() throws -> Int { Int(try smc.number("FNum")) }

    /// Whether Ftst lets apps set the fans, or nil on Macs without that key, where the mode can be set directly.
    private func unlocked() throws -> Bool? {
        do { return try smc.number("Ftst") == 1 } catch let error as SMCError where error.isMissingKey { return nil }
    }

    private func drive(_ fan: Int, percent: Double) throws {
        let low = try smc.number("F\(fan)Mn"), high = try smc.number("F\(fan)Mx")
        guard low > 0, high > low else { throw SMCError(message: "Fan \(fan + 1) reported an invalid range.") }
        // macOS takes the mode back after sleep, so check it every time.
        if try smc.number("F\(fan)Md") != 1 {
            if try unlocked() == false { try writeRetrying("Ftst", [1], attempts: 10) }
            // The mode is refused until macOS lets go, which takes a few seconds.
            try writeRetrying("F\(fan)Md", [1], attempts: 100)
        }
        let rpm = Float(low + (high - low) * percent / 100)
        try writeRetrying("F\(fan)Tg", withUnsafeBytes(of: rpm, Array.init), attempts: 10)
    }

    private func writeRetrying(_ key: String, _ bytes: [UInt8], attempts: Int) throws {
        for _ in 1..<attempts {
            if (try? smc.write(key, bytes)) != nil { return }
            wait(0.1)
        }
        try smc.write(key, bytes)
    }
}
