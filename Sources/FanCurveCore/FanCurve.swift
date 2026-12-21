public struct FanCurve: Codable, Equatable, Sendable {
    public struct Point: Codable, Equatable, Sendable {
        public var temperature: Int
        public var speed: Int

        public init(_ temperature: Int, _ speed: Int) {
            self.temperature = temperature
            self.speed = speed
        }
    }

    public static let temperatures = 30...95
    public static let pointCounts = 2...10
    /// At this temperature the fans run at full speed whatever the curve says.
    public static let fullSpeedTemperature = 95
    /// Quiet at everyday temperatures, then steep, to reach full speed before the 90s, where macOS still holds some back.
    public static let standard = FanCurve([
        Point(50, 0), Point(65, 15), Point(75, 45), Point(82, 75), Point(88, 100),
    ])

    /// Quieter, to save power, but still at full speed before the 95 °C limit.
    public static let standardBattery = FanCurve([
        Point(55, 0), Point(70, 15), Point(80, 45), Point(86, 75), Point(92, 100),
    ])

    /// The slow average the fans follow: a reading every two seconds, weighted over about 40 seconds,
    /// because cores jump several degrees between readings.
    public static func average(_ previous: Double?, adding reading: Double) -> Double {
        previous.map { $0 + (reading - $0) * 0.05 } ?? reading
    }

    public private(set) var points: [Point]

    public init(_ points: [Point]) { self.points = points }

    public var isValid: Bool {
        Self.pointCounts.contains(points.count)
            && points.allSatisfy { Self.temperatures.contains($0.temperature) && (0...100).contains($0.speed) }
            && zip(points, points.dropFirst()).allSatisfy { $0.temperature < $1.temperature && $0.speed <= $1.speed }
    }

    /// Fan speed in percent of the range between the fan's minimum and maximum RPM.
    public func speed(at temperature: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 100 }
        if temperature <= Double(first.temperature) { return Double(first.speed) }
        for (a, b) in zip(points, points.dropFirst()) where temperature <= Double(b.temperature) {
            let t = (temperature - Double(a.temperature)) / Double(b.temperature - a.temperature)
            return Double(a.speed) + t * Double(b.speed - a.speed)
        }
        return Double(last.speed)
    }

    /// Moves a point, stopping at its neighbours so the curve never slopes down.
    public mutating func movePoint(_ index: Int, temperature: Int, speed: Int) {
        let previous = index > 0 ? points[index - 1] : nil
        let next = index < points.count - 1 ? points[index + 1] : nil
        let low = previous.map { $0.temperature + 1 } ?? Self.temperatures.lowerBound
        let high = next.map { $0.temperature - 1 } ?? Self.temperatures.upperBound
        points[index].temperature = min(max(temperature, low), high)
        points[index].speed = min(max(speed, previous?.speed ?? 0), next?.speed ?? 100)
    }

    public var canRemovePoint: Bool { points.count > Self.pointCounts.lowerBound }

    public mutating func removePoint(_ index: Int) {
        if canRemovePoint { points.remove(at: index) }
    }

    /// A point on the line halfway to the next one, or to the end of the range, if there is room for it.
    public func pointToAdd(after index: Int) -> Point? {
        let start = points[index].temperature
        let end = index < points.count - 1 ? points[index + 1].temperature : Self.temperatures.upperBound
        guard points.count < Self.pointCounts.upperBound, end - start > 1 else { return nil }
        let middle = (start + end) / 2
        return Point(middle, Int(speed(at: Double(middle)).rounded()))
    }

    public mutating func addPoint(after index: Int) {
        if let point = pointToAdd(after: index) { points.insert(point, at: index + 1) }
    }
}

/// One curve for each power source.
public struct FanCurves: Codable, Equatable, Sendable {
    public static let standard = FanCurves(adapter: .standard, battery: .standardBattery)

    public var adapter: FanCurve
    public var battery: FanCurve

    public init(adapter: FanCurve, battery: FanCurve) {
        self.adapter = adapter
        self.battery = battery
    }

    public var isValid: Bool { adapter.isValid && battery.isValid }

    public subscript(onBattery onBattery: Bool) -> FanCurve {
        get { onBattery ? battery : adapter }
        set { if onBattery { battery = newValue } else { adapter = newValue } }
    }
}
