import SwiftUI

@main
struct FanCurveApp: App {
    @State private var model = FanModel()

    var body: some Scene {
        Window("Fan Curve", id: "main") {
            ContentView(model: model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 680, height: 620)

        MenuBarExtra {
            MenuContent()
        } label: {
            MenuBarLabel(model: model)
        }
    }
}

private struct MenuBarLabel: View {
    let model: FanModel

    var body: some View {
        // The label is always on screen, so it keeps the readings going while the window is closed.
        Text(model.hottest.map { "\(Int($0.temperature.rounded()))°" } ?? "–")
            .accessibilityLabel("Hottest chip temperature")
            .task { await model.run() }
    }
}

private struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Fan Curve") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Quit") { NSApp.terminate(nil) }
    }
}
