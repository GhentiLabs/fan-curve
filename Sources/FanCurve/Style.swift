import AppKit
import SwiftUI

/// The look Glide uses: a warm canvas, raised cards, rounded figures and an Ember tint.
enum Style {
    static let tint = Color(light: 0xCF4310, dark: 0xFF7A3D)
    /// For marks and strokes, where the fill value reads too dark.
    static let tintGraphic = Color(light: 0xF2551B, dark: 0xFF7A3D)
    static let canvas = Color(light: 0xF6F4F2, dark: 0x1D1C1B)
    static let cardFill = Color(light: 0xFFFFFF, dark: 0x2A2928)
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

struct SectionTitle<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 18, weight: .semibold, design: .rounded)).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
    }
}

/// One figure in a row of them: a label, the number and its unit.
struct StatTile: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(unit).font(.callout).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
