import SwiftUI

/// The look shared with Glide: a warm rail beside a white page, hairline cards and capsule controls.
/// Colour only where it shows temperature.
enum Style {
    static let rail = Color(light: 0xF5F3EF, dark: 0x151519)
    static let page = Color(light: 0xFFFFFF, dark: 0x1D1D21)
    static let ink = Color(light: 0x2B2930, dark: 0xF1F1F4)
    static let muted = Color(light: 0x6E6865, dark: 0xB0B0BA)
    /// Behind quiet controls.
    static let well = Color(light: 0xF6F4F1, dark: 0x2C2C32)
    /// Hairlines, grid lines and unfilled bars.
    static let rule = Color(light: 0xEAE6E0, dark: 0x38383F)
    /// The selected tab, and what the pointer drags.
    static let raised = Color(light: 0xFFFFFF, dark: 0x46464E)

    static let spring = Animation.spring(response: 0.3, dampingFraction: 0.8)
}

/// Where a temperature sits on the chart, and the one colour that stands for it.
enum Thermal {
    /// The temperatures the chart spans.
    static let range = 30.0...100.0

    // Each is at least 3:1 on the page and the rail, in light and dark.
    static let cool = Color(light: 0x0A7AFF, dark: 0x409CFF)
    static let warm = Color(light: 0xE8590C, dark: 0xFF7A3D)
    static let hot = Color(light: 0xE0312B, dark: 0xFF5A4F)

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

/// A capsule button: ink for the main action, quiet otherwise.
struct Pill: ButtonStyle {
    var isProminent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.medium))
            .foregroundStyle(isProminent ? Style.page : Style.ink)
            .padding(.horizontal, 15).frame(minHeight: 32)
            .background(isProminent ? Style.ink : Style.well, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : isEnabled ? 1 : 0.42)
    }
}

/// A choice between a few options, one always selected.
struct Tabs<Value: Hashable>: View {
    let label: LocalizedStringKey
    @Binding var selection: Value
    let options: [(value: Value, title: LocalizedStringKey)]
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title).font(.body.weight(.medium))
                        .foregroundStyle(isSelected ? Style.ink : Style.muted)
                        .padding(.horizontal, 13).frame(height: 28)
                        .background {
                            if isSelected {
                                Capsule().fill(Style.raised).shadow(color: .black.opacity(0.09), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Style.well, in: Capsule())
        .animation(Style.spring, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A value with a button on either side to step it.
struct ValueStepper: View {
    let label: LocalizedStringKey
    let value: String
    let step: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(Style.muted)
            HStack(spacing: 0) {
                button("minus", -1)
                Text(value).font(.body.weight(.medium)).monospacedDigit().lineLimit(1).frame(minWidth: 38)
                button("plus", 1)
            }
            .background(Style.well, in: Capsule())
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func button(_ icon: String, _ direction: Int) -> some View {
        Button { step(direction) } label: {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).frame(width: 30, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }
}
