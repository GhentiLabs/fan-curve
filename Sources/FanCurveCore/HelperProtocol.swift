import Foundation

public let helperID = "com.ghentilabs.fancurve.helper"
public let appID = "com.ghentilabs.fancurve"

public struct HelperStatus: Codable, Sendable {
    public let curves: FanCurves?
    public let error: String?
    /// The temperature the fans are set for, while a curve runs them.
    public let temperature: Double?

    public init(curves: FanCurves?, error: String?, temperature: Double?) {
        self.curves = curves
        self.error = error
        self.temperature = temperature
    }
}

@objc public protocol HelperProtocol {
    /// Replies with an encoded `HelperStatus`.
    func status(reply: @escaping (Data) -> Void)
    /// Takes encoded `FanCurves`, or nil to hand the fans back to macOS.
    func setCurves(_ data: Data?, reply: @escaping (Data) -> Void)
}
