import Foundation
import Testing
@testable import FanCurveCore

/// Stands in for the M1 fan controller, which refuses fan modes until Ftst has been set for a while.
private final class FakeSMC: SMCPort {
    var values: [String: Double] = [
        "FNum": 2, "Ftst": 0,
        "F0Md": 3, "F0Mn": 1000, "F0Mx": 6000, "F0Tg": 0,
        "F1Md": 3, "F1Mn": 1000, "F1Mx": 6000, "F1Tg": 0,
    ]
    var refusalsAfterUnlock = 20
    var broken: Set<String> = []

    init() { setTemperature(50) }

    func setTemperature(_ value: Double) { for sensor in Sensors.all { values[sensor.id] = value } }

    func setTemperatureOfCPU(_ value: Double) {
        for sensor in Sensors.all where sensor.id.hasPrefix("Tp") { values[sensor.id] = value }
    }

    func number(_ key: String) throws -> Double {
        guard let value = values[key] else { throw SMCError(message: key, isMissingKey: true) }
        return value
    }

    func write(_ key: String, _ bytes: [UInt8]) throws {
        guard values[key] != nil, !broken.contains(key) else { throw SMCError(message: key) }
        if key.hasSuffix("Md"), bytes[0] == 1, let unlock = values["Ftst"] {
            guard unlock == 1 else { throw SMCError(message: key) }
            if refusalsAfterUnlock > 0 {
                refusalsAfterUnlock -= 1
                throw SMCError(message: key)
            }
        }
        if bytes.count == 4 {
            values[key] = Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
        } else {
            values[key] = Double(bytes[0])
        }
    }

    var isWithMacOS: Bool { values["Ftst"] ?? 0 == 0 && values["F0Md"] != 1 && values["F1Md"] != 1 }
}

struct FanDriverTests {
    private let smc = FakeSMC()
    private let driver: FanDriver
    private let curve = FanCurve([.init(40, 0), .init(90, 100)])

    init() { driver = FanDriver(smc: smc, wait: { _ in }) }

    @Test func takesBothFansAndFollowsTheCurve() {
        driver.setCurve(curve)
        #expect(driver.error == nil)
        #expect(smc.values["F0Md"] == 1 && smc.values["F1Md"] == 1)
        #expect(smc.values["F0Tg"] == 2000 && smc.values["F1Tg"] == 2000)
    }

    /// As on macOS 27, where the fan controller has no Ftst key.
    @Test func controlsAndReturnsTheFansWithoutAnUnlockKey() {
        smc.values["Ftst"] = nil
        smc.values["F0Md"] = 0
        smc.values["F1Md"] = 0
        driver.setCurve(curve)
        #expect(driver.error == nil)
        #expect(smc.values["F0Md"] == 1 && smc.values["F1Md"] == 1)
        #expect(smc.values["F0Tg"] == 2000 && smc.values["F1Tg"] == 2000)
        driver.setCurve(nil)
        #expect(smc.isWithMacOS && driver.error == nil)
    }

    @Test func oneHotSensorDrivesTheFans() {
        smc.values["Tg0T"] = 80
        driver.setCurve(curve)
        #expect(smc.values["F0Tg"] == 5000)
    }

    @Test func runsAtFullSpeedWhenHotWhateverTheCurveSays() {
        driver.setCurve(FanCurve([.init(40, 0), .init(90, 0)]))
        #expect(smc.values["F0Tg"] == 1000)
        smc.values["Tp01"] = 95
        driver.tick()
        // One reading can be a spike; three in a row, six seconds, are not.
        #expect(smc.values["F0Tg"] == 1000)
        for _ in 0..<2 { driver.tick() }
        #expect(smc.values["F0Tg"] == 6000)
    }

    @Test func slowsDownGradually() {
        smc.setTemperature(90)
        driver.setCurve(curve)
        smc.setTemperature(30)
        for _ in 0..<3 { driver.tick() }
        #expect(smc.values["F0Tg"]! > 5000)
        for _ in 0..<400 { driver.tick() }
        #expect(smc.values["F0Tg"] == 1000)
    }

    /// The hottest core jumps several degrees between readings; the fans used to chase every jump.
    @Test func holdsASteadySpeedWhileReadingsJumpAround() {
        let jumps: [Double] = [-5, 6, -3, 8, 0, -4, 5, -1, 7, -6, 2, -2]
        smc.setTemperature(65)
        driver.setCurve(curve)
        var targets: [Double] = []
        for tick in 0..<300 {
            smc.values["Tp01"] = 65 + jumps[tick % jumps.count]
            driver.tick()
            if tick >= 150 { targets.append(smc.values["F0Tg"]!) }
        }
        #expect(Set(targets).count == 1)
        // The curve asks for 3500 RPM at the average.
        #expect((3500...3900).contains(targets.last!))
    }

    /// Three minutes of work, three of rest, as when building over and over.
    @Test func keepsOneSpeedThroughWorkThatComesAndGoes() {
        smc.setTemperature(80)
        driver.setCurve(curve)
        var targets: Set<Double> = []
        for tick in 0..<900 {
            smc.setTemperature(tick / 90 % 2 == 0 ? 80 : 60)
            driver.tick()
            targets.insert(smc.values["F0Tg"]!)
        }
        #expect(targets == [5000])
    }

    /// The GPU's sensors stop answering for several seconds as it falls asleep.
    @Test func keepsTheSpeedWhileSensorsMissAFewReadings() {
        smc.setTemperature(80)
        driver.setCurve(curve)
        for sensor in Sensors.all where sensor.id.hasPrefix("Tg") { smc.values[sensor.id] = 0 }
        smc.setTemperatureOfCPU(60)
        for _ in 0..<5 { driver.tick() }
        #expect(driver.error == nil)
        #expect(smc.values["F0Md"] == 1 && smc.values["F0Tg"] == 5000)
        smc.setTemperature(60)
        driver.tick()
        #expect(smc.values["F0Tg"] == 5000)
    }

    @Test func followsAnEditedCurveWithoutWaiting() {
        smc.setTemperature(80)
        driver.setCurve(curve)
        for _ in 0..<4 { driver.setCurve(FanCurve([.init(40, 0), .init(80, 76)])) }
        #expect(smc.values["F0Tg"] == 4800)
    }

    @Test func speedsUpWhenTheLoadStays() {
        driver.setCurve(curve)
        smc.setTemperature(85)
        for _ in 0..<60 { driver.tick() }
        #expect(smc.values["F0Tg"]! > 4500)
    }

    @Test(arguments: ["Tp", "Tg"])
    func returnsTheFansWhenSensorsStopAnswering(prefix: String) {
        driver.setCurve(curve)
        for sensor in Sensors.all where sensor.id.hasPrefix(prefix) { smc.values[sensor.id] = 0 }
        for _ in 0..<Sensors.patience { driver.tick() }
        #expect(smc.isWithMacOS)
        #expect(driver.error != nil)
        smc.setTemperature(50)
        driver.tick()
        #expect(smc.values["F0Tg"] == 2000 && driver.error == nil)
    }

    @Test func keepsTheFansWhileTheGPUSleeps() {
        for sensor in Sensors.all where sensor.id.hasPrefix("Tg") { smc.values[sensor.id] = 9.2 }
        driver.setCurve(curve)
        #expect(driver.error == nil)
        #expect(smc.values["F0Tg"] == 2000)
    }

    @Test func returnsTheFansWhenOneCannotBeSet() {
        smc.broken = ["F1Tg"]
        driver.setCurve(curve)
        #expect(smc.isWithMacOS)
        #expect(driver.error != nil)
    }

    @Test func retriesUntilTheFansAreReturned() {
        driver.setCurve(curve)
        smc.broken = ["Ftst"]
        driver.setCurve(nil)
        #expect(driver.error != nil)
        smc.broken = []
        driver.tick()
        #expect(smc.isWithMacOS && driver.error == nil)
    }

    @Test func takesTheFansBackAfterSleep() {
        driver.setCurve(curve)
        smc.values["Ftst"] = 0
        smc.values["F0Md"] = 3
        smc.values["F1Md"] = 3
        driver.tick()
        #expect(smc.values["F0Md"] == 1 && smc.values["F1Md"] == 1)
    }

    @Test func leavesTheFansAloneWithoutACurve() {
        smc.values["Ftst"] = 1 // another fan app
        driver.setCurve(nil)
        #expect(smc.values["Ftst"] == 1)
    }
}
