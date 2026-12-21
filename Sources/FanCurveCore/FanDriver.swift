import Foundation

/// Runs the fans from a curve. Not thread safe: call it from one queue.
public final class FanDriver {
    private var curve: FanCurve?
    public private(set) var error: String?

    private let smc: SMCPort
    private let wait: (TimeInterval) -> Void
    private var controlling = false
    private var recent: [Double] = []
    private var smoothed: Double?
    private var percent = 0.0
    private var isMoving = false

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
            release()
            error = error ?? "Temperature sensors are not answering. macOS is controlling the fans."
            return
        }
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
        smoothed = nil
        percent = 0
        isMoving = false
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

    private func nextSpeed(_ hottest: Double, _ curve: FanCurve) -> Double {
        recent = (recent + [hottest]).suffix(3)
        let average = FanCurve.average(smoothed, adding: hottest)
        let target = curve.speed(at: average)
        if recent.reduce(0, +) / Double(recent.count) >= Double(FanCurve.fullSpeedTemperature) {
            percent = 100
        } else if smoothed == nil {
            percent = target
        } else {
            // Hold a speed until the curve asks for one a few points away, then go there gently, so the fans settle.
            // The flat ends of the curve are exact, so there the fans go all the way.
            let ends = [curve.points.first?.speed, curve.points.last?.speed].compactMap { $0.map(Double.init) }
            if abs(target - percent) >= 6 || ends.contains(target) { isMoving = true }
            if isMoving {
                percent = min(max(target, percent - 1), percent + 4)
                isMoving = percent != target
            }
        }
        smoothed = average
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
