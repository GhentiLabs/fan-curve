import SwiftUI

/// What the Mac is doing now on the left, what the fans should do about it on the right.
struct ContentView: View {
    @Bindable var model: FanModel

    /// Follows the temperature the fans are set for, so it does not flicker. Grey while macOS runs them.
    private var tint: Color {
        guard model.isRunning, let temperature = model.temperature else { return Style.muted }
        return Thermal.tint(at: temperature)
    }

    var body: some View {
        HStack(spacing: 0) {
            Rail(model: model, tint: tint)
                .frame(width: 236)
            VStack(alignment: .leading, spacing: 24) {
                Headline(model: model)
                CurveEditor(model: model, tint: tint)
            }
            .padding(.horizontal, 30).padding(.top, 28).padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Style.page)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Style.rule) }
            .shadow(color: .black.opacity(0.04), radius: 12, y: 3)
            .padding([.top, .trailing, .bottom], 7)
            .ignoresSafeArea(.container, edges: .top)
        }
        .frame(minWidth: 860, minHeight: 560)
        .foregroundStyle(Style.ink)
        .background(Style.rail.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.6), value: tint)
    }
}

/// Who runs the fans, or what stands in the way, with the button that changes it.
private struct Headline: View {
    let model: FanModel

    private var title: LocalizedStringKey {
        if model.needsApproval { return "Allow Fan Curve in Login Items" }
        if model.error != nil { return "Fan Curve has a problem" }
        if !model.isOn { return "macOS controls the fans" }
        return model.isOnBattery ? "Your battery curve controls the fans" : "Your curve controls the fans"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
                if !model.needsApproval, let error = model.error {
                    Text(error).foregroundStyle(Style.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            let opensLoginItems = model.needsApproval || model.isHelperSilent
            if model.isOn {
                Button("Turn Off") { model.isOn = false }.buttonStyle(Pill())
            } else {
                Button("Turn On") { model.isOn = true }.buttonStyle(Pill(isProminent: true))
            }
            if opensLoginItems {
                Button("Open Login Items", action: model.openLoginItems).buttonStyle(Pill(isProminent: true))
            }
        }
        .animation(Style.spring, value: model.isOn)
    }
}
