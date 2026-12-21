import FanCurveCore
import SwiftUI

/// The live side of the window: temperature, fans and sensors.
struct Rail: View {
    let model: FanModel
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34).accessibilityHidden(true)
                Text("Fan Curve").font(.title3.weight(.semibold))
            }
            .padding(.leading, -4)
            VStack(alignment: .leading, spacing: 0) {
                Text("Hottest sensor").foregroundStyle(Style.muted)
                Text(model.hottest.map { "\(Int($0.temperature.rounded()))°" } ?? "–")
                    .font(.system(size: 56, weight: .semibold)).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 18) {
                ForEach(model.fans) { FanRow(fan: $0, tint: tint) }
            }
            SensorGroups(readings: model.readings)
        }
        .padding(.horizontal, 20).padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct FanRow: View {
    let fan: Fan
    let tint: Color

    /// The speed as a share of the fan's range.
    private var share: Double {
        fan.max > fan.min ? min(max(Double(fan.rpm - fan.min) / Double(fan.max - fan.min), 0), 1) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Fan \(fan.id + 1)").foregroundStyle(Style.muted)
                Spacer()
                Text(fan.rpm.formatted()).font(.title3.weight(.semibold)).monospacedDigit()
                Text("RPM").font(.callout).foregroundStyle(Style.muted)
            }
            Capsule().fill(Style.rule).frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geometry in
                        // Never narrower than a dot, so a fan at its slowest still shows.
                        Capsule().fill(tint).frame(width: max(geometry.size.width * share, geometry.size.height))
                    }
                }
        }
        .animation(.smooth, value: fan)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fan \(fan.id + 1)")
        .accessibilityValue("\(fan.rpm) RPM, \(Int((share * 100).rounded())) percent of its range")
    }
}

/// The hottest sensor of each kind; a click lists the rest.
private struct SensorGroups: View {
    let readings: [Reading]
    @State private var open: String?

    private let groups: [(title: LocalizedStringKey, prefix: String)] = [
        ("Performance cores", "Performance"), ("Efficiency cores", "Efficiency"), ("GPU", "GPU"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(groups, id: \.prefix) { group in
                    let members = readings.filter { $0.name.hasPrefix(group.prefix) }
                    let isOpen = open == group.prefix
                    Button { open = isOpen ? nil : group.prefix } label: {
                        HStack(spacing: 6) {
                            Text(group.title)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Style.muted)
                                .rotationEffect(.degrees(isOpen ? 90 : 0))
                            Spacer()
                            Text(members.max { $0.temperature < $1.temperature }.text).monospacedDigit()
                        }
                        .frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(members.max { $0.temperature < $1.temperature }.text)
                    .accessibilityHint(isOpen ? "Hides each sensor" : "Shows each sensor")
                    if isOpen {
                        ForEach(members) { reading in
                            HStack {
                                Text(reading.name)
                                Spacer()
                                Text(Optional(reading).text).monospacedDigit()
                            }
                            .font(.callout).foregroundStyle(Style.muted)
                            .padding(.leading, 12).frame(height: 24)
                            .accessibilityElement(children: .combine)
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .animation(Style.spring, value: open)
    }
}

private extension Optional<Reading> {
    var text: String {
        guard let self else { return "–" }
        return self.isAsleep ? String(localized: "Off") : "\(Int(self.temperature.rounded()))°"
    }
}
