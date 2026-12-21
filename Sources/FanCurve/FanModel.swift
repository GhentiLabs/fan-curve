import AppKit
import FanCurveCore
import Observation
import ServiceManagement

struct Fan: Identifiable, Equatable {
    let id: Int
    let rpm: Int
    /// The slowest and fastest this fan can turn.
    let min: Int
    let max: Int
}

@MainActor @Observable
final class FanModel {
    var curves: FanCurves { didSet { save() } }
    var isOn: Bool { didSet { save(); if isOn { register() } } }
    /// The hottest sensor in whole degrees.
    private(set) var hottest: Int?
    /// The sensors and fans stand still while the window is hidden.
    private(set) var readings: [Reading] = []
    private(set) var fans: [Fan] = []
    /// The temperature the helper has set the fans for.
    private(set) var temperature: Double?
    private(set) var isOnBattery = Power.isOnBattery
    let hasBattery = Power.hasBattery
    private(set) var error: String?
    private(set) var needsApproval = false
    private(set) var isHelperSilent = false

    /// Whether the window's curve is what runs the fans.
    var isRunning: Bool { isOn && !needsApproval && error == nil }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let service = SMAppService.daemon(plistName: "\(helperID).plist")
    @ObservationIgnored private var smc: SMC?
    @ObservationIgnored private var missed = 0

    init() {
        isOn = defaults.bool(forKey: "isOn")
        let defaults = UserDefaults.standard
        func saved(_ key: String) -> FanCurve? {
            let curve = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(FanCurve.self, from: $0) }
            return curve?.isValid == true ? curve : nil
        }
        curves = FanCurves(adapter: saved("curve") ?? .standard, battery: saved("batteryCurve") ?? .standardBattery)
    }

    /// For rendering the window without hardware.
    init(readings: [Reading], fans: [Fan], isOn: Bool) {
        self.readings = readings
        self.fans = fans
        temperature = Sensors.hottest(readings)?.temperature
        hottest = Sensors.hottest(readings).map { Int($0.temperature.rounded()) }
        self.isOn = isOn
        curves = .standard
    }

    func run() async {
        guard Sensors.isSupportedMac else {
            error = "Fan Curve only supports Macs with an M1 chip."
            return
        }
        do { smc = try SMC() } catch {
            self.error = error.localizedDescription
            return
        }
        while !Task.isCancelled {
            // The first reading can come before the window does.
            let isVisible = readings.isEmpty
                || NSApp.windows.contains { $0.canBecomeMain && $0.occlusionState.contains(.visible) }
            refresh(isVisible: isVisible)
            await syncHelper()
            try? await Task.sleep(for: .seconds(isVisible ? 2 : 5))
        }
    }

    /// Call before an edit, so Undo returns to the curves as they are now.
    func rememberCurves(_ undoManager: UndoManager?) {
        let old = curves
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.rememberCurves(undoManager)
                model.curves = old
            }
        }
    }

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    private func refresh(isVisible: Bool) {
        guard let smc else { return }
        let latest = Sensors.read(smc)
        let hottest = Sensors.hottest(latest)
        missed = hottest == nil ? missed + 1 : 0
        // Keep the last full set through the short gaps the helper also rides out.
        if missed == 0 || missed >= Sensors.patience {
            self.hottest = hottest.map { Int($0.temperature.rounded()) }
            if isVisible { readings = latest }
        }
        isOnBattery = Power.isOnBattery
        guard isVisible else { return }
        fans = (0..<Int((try? smc.number("FNum")) ?? 0)).compactMap { id in
            guard let rpm = try? smc.number("F\(id)Ac"), let min = try? smc.number("F\(id)Mn"),
                  let max = try? smc.number("F\(id)Mx") else { return nil }
            // To the nearest 50, and only once it has moved by that much, because a steady fan wavers by a few RPM.
            let shown = fans.first { $0.id == id && abs(Double($0.rpm) - rpm) < 50 }
            return shown ?? Fan(id: id, rpm: Int((rpm / 50).rounded()) * 50, min: Int(min), max: Int(max))
        }
    }

    private func register() {
        guard Sensors.isSupportedMac, service.status != .enabled else { return }
        do { try service.register() } catch {
            // Registering also throws while approval is pending, which `needsApproval` covers.
            if service.status != .requiresApproval { self.error = error.localizedDescription }
        }
        if service.status == .requiresApproval { openLoginItems() }
    }

    /// Makes the helper's curves match the window's.
    private func syncHelper() async {
        let wanted = isOn ? curves : nil
        var status = await call { $0.status(reply: $1) }
        if let current = status, current.curves != wanted {
            let data = wanted.flatMap { try? JSONEncoder().encode($0) }
            status = await call { $0.setCurves(data, reply: $1) }
        }
        if let status {
            needsApproval = false
            isHelperSilent = false
            temperature = status.temperature
            error = status.error
            return
        }
        // Only a silent helper needs explaining, and asking macOS for its state is slow.
        let registration = service.status
        needsApproval = isOn && registration == .requiresApproval
        temperature = nil
        isHelperSilent = registration == .enabled
        guard isHelperSilent else {
            if !isOn {
                error = nil
            } else if !needsApproval, error == nil {
                error = "The background helper is not installed. Turn Fan Curve off and on again."
            }
            return
        }
        error = "The background helper is not responding. In Login Items, turn Fan Curve off and on again."
    }

    private func call(_ body: (HelperProtocol, @escaping (Data) -> Void) -> Void) async -> HelperStatus? {
        let connection = NSXPCConnection(machServiceName: helperID, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: HelperProtocol.self)
        connection.resume()
        defer { connection.invalidate() }
        let data: Data? = await withCheckedContinuation { continuation in
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in continuation.resume(returning: nil) }
            body(proxy as! HelperProtocol) { continuation.resume(returning: $0) }
        }
        return data.flatMap { try? JSONDecoder().decode(HelperStatus.self, from: $0) }
    }

    private func save() {
        defaults.set(isOn, forKey: "isOn")
        defaults.set(try? JSONEncoder().encode(curves.adapter), forKey: "curve")
        defaults.set(try? JSONEncoder().encode(curves.battery), forKey: "batteryCurve")
    }
}
