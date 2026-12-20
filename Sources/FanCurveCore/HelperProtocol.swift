import Foundation

public let helperID = "com.ghentilabs.fancurve.helper"
public let appID = "com.ghentilabs.fancurve"

public struct HelperStatus: Codable, Sendable {
    public let curve: FanCurve?
    public let error: String?

    public init(curve: FanCurve?, error: String?) {
        self.curve = curve
        self.error = error
    }
}

@objc public protocol HelperProtocol {
    /// Replies with an encoded `HelperStatus`.
    func status(reply: @escaping (Data) -> Void)
    /// Takes an encoded `FanCurve`, or nil to hand the fans back to macOS.
    func setCurve(_ data: Data?, reply: @escaping (Data) -> Void)
}
