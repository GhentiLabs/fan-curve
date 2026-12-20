import FanCurveCore
import Foundation

let curveFile = URL(filePath: "/Library/Application Support/Fan Curve/curve.json")
let queue = DispatchQueue(label: helperID)

final class Helper: NSObject, NSXPCListenerDelegate, HelperProtocol {
    private let driver: FanDriver

    init(driver: FanDriver) { self.driver = driver }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: HelperProtocol.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func status(reply: @escaping (Data) -> Void) {
        queue.async { reply(self.encodedStatus()) }
    }

    func setCurve(_ data: Data?, reply: @escaping (Data) -> Void) {
        queue.async {
            let curve = data.flatMap { try? JSONDecoder().decode(FanCurve.self, from: $0) }
            if let data {
                guard curve?.isValid == true else {
                    return reply(self.encodedStatus(error: "The curve is not valid."))
                }
                self.driver.setCurve(curve)
                do {
                    try FileManager.default.createDirectory(at: curveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try data.write(to: curveFile, options: .atomic)
                } catch {
                    return reply(self.encodedStatus(error: "The curve could not be saved. \(error.localizedDescription)"))
                }
            } else {
                self.driver.setCurve(nil)
                try? FileManager.default.removeItem(at: curveFile)
            }
            reply(self.encodedStatus())
        }
    }

    private func encodedStatus(error: String? = nil) -> Data {
        try! JSONEncoder().encode(HelperStatus(curve: driver.curve, error: error ?? driver.error))
    }
}

guard Sensors.isSupportedMac else {
    FileHandle.standardError.write(Data("Unsupported Mac\n".utf8))
    exit(1)
}
let driver = FanDriver(smc: try SMC())

signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: queue)
termination.setEventHandler {
    driver.release()
    exit(0)
}
termination.resume()

let timer = DispatchSource.makeTimerSource(queue: queue)
timer.schedule(deadline: .now(), repeating: 2)
timer.setEventHandler { driver.tick() }

queue.async {
    if let data = try? Data(contentsOf: curveFile) {
        let saved = try? JSONDecoder().decode(FanCurve.self, from: data)
        driver.setCurve(saved?.isValid == true ? saved : .standard)
    }
    timer.resume()
}

let helper = Helper(driver: driver)
let listener = NSXPCListener(machServiceName: helperID)
listener.setConnectionCodeSigningRequirement(
    "identifier \"\(appID)\" and anchor apple generic and certificate leaf[subject.OU] = \"KSH6P6Y39N\"")
listener.delegate = helper
listener.resume()
dispatchMain()
