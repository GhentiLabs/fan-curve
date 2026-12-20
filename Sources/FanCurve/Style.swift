import SwiftUI

/// White type on a sky that takes its colour from the chip's temperature.
enum Style {
    /// Labels and units; at least 5:1 on the sky and on a tile.
    static let secondary = Color.white.opacity(0.74)
    static let track = Color.white.opacity(0.14)
    static let warning = Color(red: 1, green: 0.82, blue: 0.29)

    /// The live figures.
    static let figure = Font.system(size: 22, weight: .semibold, design: .rounded)
}

/// One scale from cool to hot, used for the sky, the curve and the sensor bars.
enum Thermal {
    /// The temperatures the chart spans.
    static let range = 30.0...100.0

    private static let stops: [(temperature: Double, red: Double, green: Double, blue: Double)] = [
        (30, 0x48, 0xB8, 0xFF), (50, 0x6C, 0x8C, 0xFF), (65, 0xA9, 0x74, 0xFF),
        (78, 0xFF, 0x5C, 0x8A), (90, 0xFF, 0x4F, 0x64), (100, 0xFF, 0x3D, 0x3D),
    ]

    /// The scale laid across the chart's range.
    static let gradient = LinearGradient(
        stops: stops.map { .init(color: color(at: $0.temperature), location: share(of: $0.temperature)) },
        startPoint: .leading, endPoint: .trailing)

    /// How far along the chart's range a temperature sits.
    static func share(of temperature: Double) -> Double {
        let clamped = min(max(temperature, range.lowerBound), range.upperBound)
        return (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    static func color(at temperature: Double, brightness: Double = 1) -> Color {
        let clamped = min(max(temperature, range.lowerBound), range.upperBound)
        let upper = stops.firstIndex { $0.temperature >= clamped } ?? stops.count - 1
        let a = stops[max(upper - 1, 0)], b = stops[upper]
        let t = b.temperature > a.temperature ? (clamped - a.temperature) / (b.temperature - a.temperature) : 0
        func mix(_ x: Double, _ y: Double) -> Double { (x + (y - x) * t) / 255 * brightness }
        return Color(red: mix(a.red, b.red), green: mix(a.green, b.green), blue: mix(a.blue, b.blue))
    }

    /// The window's background, darker at the top; dark enough for white text throughout.
    static func sky(at temperature: Double) -> LinearGradient {
        LinearGradient(
            colors: [color(at: temperature, brightness: 0.22), color(at: temperature, brightness: 0.46)],
            startPoint: .top, endPoint: .bottom)
    }
}

extension View {
    /// A darker panel on the sky.
    func tile() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
