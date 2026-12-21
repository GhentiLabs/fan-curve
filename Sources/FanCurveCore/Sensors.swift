import Foundation

public struct Sensor: Identifiable, Sendable {
    public let id: String
    public let name: String
}

public struct Reading: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let temperature: Double
    public var isAsleep: Bool { temperature < 10 }

    public init(id: String, name: String, temperature: Double) {
        self.id = id
        self.name = name
        self.temperature = temperature
    }
}

public enum Sensors {
    // M1 family key names from exelban/stats (MIT), Modules/Sensors/values.swift.
    // shortcut: M1 only, add a table per chip generation to support other Macs.
    public static let all = [
        Sensor(id: "Tp01", name: "Performance core 1"), Sensor(id: "Tp05", name: "Performance core 2"),
        Sensor(id: "Tp0D", name: "Performance core 3"), Sensor(id: "Tp0H", name: "Performance core 4"),
        Sensor(id: "Tp0L", name: "Performance core 5"), Sensor(id: "Tp0P", name: "Performance core 6"),
        Sensor(id: "Tp0X", name: "Performance core 7"), Sensor(id: "Tp0b", name: "Performance core 8"),
        Sensor(id: "Tp09", name: "Efficiency core 1"), Sensor(id: "Tp0T", name: "Efficiency core 2"),
        Sensor(id: "Tg05", name: "GPU 1"), Sensor(id: "Tg0D", name: "GPU 2"),
        Sensor(id: "Tg0L", name: "GPU 3"), Sensor(id: "Tg0T", name: "GPU 4"),
    ]

    /// How many readings in a row may go missing. The GPU's sensors stop answering for several seconds as it falls asleep.
    public static let patience = 10

    public static var isSupportedMac: Bool {
        var buffer = [CChar](repeating: 0, count: 128)
        var size = buffer.count
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer).hasPrefix("Apple M1")
    }

    public static func read(_ smc: SMCPort) -> [Reading] {
        all.compactMap { sensor in
            // A core that is powered down answers with about 9 °C. One that has failed answers 0 or not at all.
            guard let value = try? smc.number(sensor.id), (5...130).contains(value) else { return nil }
            return Reading(id: sensor.id, name: sensor.name, temperature: value)
        }
    }

    /// The hottest reading, or nil when too few CPU or GPU sensors answer to trust it.
    public static func hottest(_ readings: [Reading]) -> Reading? {
        let gpu = readings.filter { $0.id.hasPrefix("Tg") }.count
        guard readings.count - gpu >= 5, gpu >= 2 else { return nil }
        return readings.max { $0.temperature < $1.temperature }
    }
}
