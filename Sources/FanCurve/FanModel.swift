import FanCurveCore
import Foundation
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
    private(set) var readings: [Reading] = []
    private(set) var fans: [Fan] = []
    /// The slow average of the hottest sensor, which the fans follow.
    /// shortcut: starts over when the app opens, so it can differ from the helper's for the first minute.
    private(set) var average: Double?
    private(set) var isOnBattery = Power.isOnBattery
    let hasBattery = Power.hasBattery
    private(set) var error: String?
    private(set) var needsApproval = false
    private(set) var isHelperSilent = false

    var hottest: Reading? { Sensors.hottest(readings) }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let service = SMAppService.daemon(plistName: "\(helperID).plist")
    @ObservationIgnored private var smc: SMC?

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
        average = Sensors.hottest(readings)?.temperature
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
            refresh()
            await syncHelper()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    private func refresh() {
        guard let smc else { return }
        readings = Sensors.read(smc)
        average = hottest.map { FanCurve.average(average, adding: $0.temperature) }
        isOnBattery = Power.isOnBattery
        fans = (0..<Int((try? smc.number("FNum")) ?? 0)).compactMap { id in
            guard let rpm = try? smc.number("F\(id)Ac"), let min = try? smc.number("F\(id)Mn"),
                  let max = try? smc.number("F\(id)Mx") else { return nil }
            return Fan(id: id, rpm: Int(rpm), min: Int(min), max: Int(max))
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
        needsApproval = isOn && service.status == .requiresApproval
        guard service.status == .enabled else {
            isHelperSilent = false
            if !isOn {
                error = nil
            } else if !needsApproval, error == nil {
                error = "The background helper is not installed. Choose macOS, then My Curve."
            }
            return
        }
        let wanted = isOn ? curves : nil
        var status = await call { $0.status(reply: $1) }
        if let current = status, current.curves != wanted {
            let data = wanted.flatMap { try? JSONEncoder().encode($0) }
            status = await call { $0.setCurves(data, reply: $1) }
        }
        isHelperSilent = status == nil
        error = status.map(\.error) ?? "The background helper is not responding. Turn Fan Curve off and on again in Login Items."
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
