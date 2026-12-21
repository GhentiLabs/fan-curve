import FanCurveCore
import Foundation

let curveFile = URL(filePath: "/Library/Application Support/Fan Curve/curve.json")
let queue = DispatchQueue(label: helperID)

final class Helper: NSObject, NSXPCListenerDelegate, HelperProtocol {
    private let driver: FanDriver
    private var curves: FanCurves?

    init(driver: FanDriver) { self.driver = driver }

    /// Runs the fans from the curve for the current power source. Call it on `queue` every two seconds.
    func tick() { driver.setCurve(curves?[onBattery: Power.isOnBattery]) }

    /// Starts with the saved curves, if the fans were running from them.
    func restore() {
        guard let data = try? Data(contentsOf: curveFile) else { return }
        let saved = try? JSONDecoder().decode(FanCurves.self, from: data)
        curves = saved?.isValid == true ? saved : .standard
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: HelperProtocol.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func status(reply: @escaping (Data) -> Void) {
        queue.async { reply(self.encodedStatus()) }
    }

    func setCurves(_ data: Data?, reply: @escaping (Data) -> Void) {
        queue.async {
            let curves = data.flatMap { try? JSONDecoder().decode(FanCurves.self, from: $0) }
            if let data {
                guard curves?.isValid == true else {
                    return reply(self.encodedStatus(error: "The curve is not valid."))
                }
                self.curves = curves
                self.tick()
                do {
                    try FileManager.default.createDirectory(at: curveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try data.write(to: curveFile, options: .atomic)
                } catch {
                    return reply(self.encodedStatus(error: "The curve could not be saved. \(error.localizedDescription)"))
                }
            } else {
                self.curves = nil
                self.tick()
                try? FileManager.default.removeItem(at: curveFile)
            }
            reply(self.encodedStatus())
        }
    }

    private func encodedStatus(error: String? = nil) -> Data {
        try! JSONEncoder().encode(HelperStatus(curves: curves, error: error ?? driver.error, temperature: driver.temperature))
    }
}

guard Sensors.isSupportedMac else {
    FileHandle.standardError.write(Data("Unsupported Mac\n".utf8))
    exit(1)
}
let driver = FanDriver(smc: try SMC())
let helper = Helper(driver: driver)

signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
termination.setEventHandler {
    driver.release()
    exit(0)
}
termination.resume()

let timer = DispatchSource.makeTimerSource(queue: queue)
timer.schedule(deadline: .now(), repeating: 2)
timer.setEventHandler { helper.tick() }

queue.async {
    helper.restore()
    timer.resume()
}

let listener = NSXPCListener(machServiceName: helperID)
listener.setConnectionCodeSigningRequirement(
    "identifier \"\(appID)\" and anchor apple generic and certificate leaf[subject.OU] = \"KSH6P6Y39N\"")
listener.delegate = helper
listener.resume()
dispatchMain()
