import AppKit
import SwiftUI

/// The look Glide uses: a warm canvas, raised cards, rounded figures and an Ember tint.
enum Style {
    static let tint = Color(light: 0xCF4310, dark: 0xFF7A3D)
    /// For marks and strokes, where the fill value reads too dark.
    static let tintGraphic = Color(light: 0xF2551B, dark: 0xFF7A3D)
    /// For filled controls, dark enough for white text in both appearances.
    static let fill = Color(light: 0xCF4310, dark: 0xCF4310)
    static let muted = Color(light: 0x6B655F, dark: 0xA8A29B)
    static let idle = Color(light: 0x7A746E, dark: 0xA39D96)
    static let error = Color(light: 0xB3261E, dark: 0xFF8A80)
    static let canvas = Color(light: 0xF6F4F2, dark: 0x1D1C1B)
    static let cardFill = Color(light: 0xFFFFFF, dark: 0x2A2928)

    /// The headline and the live figures.
    static let figure = Font.system(size: 24, weight: .semibold, design: .rounded)
}

private extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}

extension View {
    /// A raised card with a hairline edge.
    func card(padding: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        return self.padding(padding)
            .background(shape.fill(Style.cardFill))
            .overlay(shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }
}
