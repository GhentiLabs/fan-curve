import SwiftUI

/// Dark type on a warm canvas with white cards; colour only where it shows temperature.
enum Style {
    static let canvas = Color(light: 0xF6F3EE, dark: 0x121212)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    /// The main button and the readout while dragging.
    static let ink = Color(light: 0x1C1C1E, dark: 0xF5F5F7)
    static let onInk = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    /// Labels and units; at least 4.5:1 on the canvas, a card and a track.
    static let secondary = Color(light: 0x5F5F64, dark: 0xA1A1A6)
    /// Unfilled gauges and bars, grid lines, and the well behind quiet controls.
    static let track = Color(light: 0xE9E5DE, dark: 0x2C2C2E)
    /// The selected segment.
    static let thumb = Color(light: 0xFFFFFF, dark: 0x48484A)
    static let warning = Thermal.warm

    /// The live figures.
    static let figure = Font.system(size: 22, weight: .semibold, design: .rounded)
}

/// Where a temperature sits on the chart, and the one colour that stands for it.
enum Thermal {
    /// The temperatures the chart spans.
    static let range = 30.0...100.0

    // Each is at least 3:1 on a card, in light and dark.
    static let cool = Color(light: 0x0A7AFF, dark: 0x409CFF)
    static let warm = Color(light: 0xE8650A, dark: 0xFF8C42)
    static let hot = Color(light: 0xE5352B, dark: 0xFF5A4F)

    /// How far along the chart's range a temperature sits.
    static func share(of temperature: Double) -> Double {
        let clamped = min(max(temperature, range.lowerBound), range.upperBound)
        return (clamped - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    static func tint(at temperature: Double) -> Color {
        temperature >= 80 ? hot : temperature >= 60 ? warm : cool
    }
}

private extension Color {
    init(light: Int, dark: Int) {
        func color(_ hex: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light) })
    }
}

extension View {
    /// A white panel lifted off the canvas.
    func card() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Style.card)
                    .shadow(color: .black.opacity(0.06), radius: 14, y: 4)
            }
    }
}
