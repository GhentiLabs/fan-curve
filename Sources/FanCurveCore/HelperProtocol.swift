import Foundation

public let helperID = "com.ghentilabs.fancurve.helper"
public let appID = "com.ghentilabs.fancurve"

public struct HelperStatus: Codable, Sendable {
    public let curves: FanCurves?
    public let error: String?

    public init(curves: FanCurves?, error: String?) {
        self.curves = curves
        self.error = error
    }
}

@objc public protocol HelperProtocol {
    /// Replies with an encoded `HelperStatus`.
    func status(reply: @escaping (Data) -> Void)
    /// Takes encoded `FanCurves`, or nil to hand the fans back to macOS.
    func setCurves(_ data: Data?, reply: @escaping (Data) -> Void)
}
