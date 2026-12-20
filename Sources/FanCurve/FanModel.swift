import FanCurveCore
import Foundation
import Observation
import ServiceManagement

struct Fan: Identifiable, Equatable {
    let id: Int
    let rpm: Int
}

@MainActor @Observable
final class FanModel {
    var curve: FanCurve { didSet { save() } }
    var isOn: Bool { didSet { save(); if isOn { register() } } }
    private(set) var readings: [Reading] = []
    private(set) var fans: [Fan] = []
    private(set) var error: String?
    private(set) var needsApproval = false

    var hottest: Reading? { Sensors.hottest(readings) }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let service = SMAppService.daemon(plistName: "\(helperID).plist")
    @ObservationIgnored private var smc: SMC?

    init() {
        isOn = defaults.bool(forKey: "isOn")
        let saved = defaults.data(forKey: "curve").flatMap { try? JSONDecoder().decode(FanCurve.self, from: $0) }
        curve = saved?.isValid == true ? saved! : .standard
    }

    /// For rendering the window without hardware.
    init(readings: [Reading], fans: [Fan], isOn: Bool) {
        self.readings = readings
        self.fans = fans
        self.isOn = isOn
        curve = .standard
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
        fans = (0..<Int((try? smc.number("FNum")) ?? 0)).compactMap { id in
            (try? smc.number("F\(id)Ac")).map { Fan(id: id, rpm: Int($0)) }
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

    /// Makes the helper's curve match the window's.
    private func syncHelper() async {
        needsApproval = isOn && service.status == .requiresApproval
        guard service.status == .enabled else {
            if !isOn {
                error = nil
            } else if !needsApproval, error == nil {
                error = "The background helper is not installed. Turn the curve off and on again."
            }
            return
        }
        let wanted = isOn ? curve : nil
        var status = await call { $0.status(reply: $1) }
        if let current = status, current.curve != wanted {
            let data = wanted.flatMap { try? JSONEncoder().encode($0) }
            status = await call { $0.setCurve(data, reply: $1) }
        }
        error = status.map(\.error) ?? "The background helper is not responding."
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
        defaults.set(try? JSONEncoder().encode(curve), forKey: "curve")
    }
}
