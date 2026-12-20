import Foundation
import IOKit

public protocol SMCPort {
    func number(_ key: String) throws -> Double
    func write(_ key: String, _ bytes: [UInt8]) throws
}

public struct SMCError: LocalizedError {
    let message: String
    var isMissingKey = false
    public var errorDescription: String? { message }
}

/// Reading needs no privileges; writing needs root.
public final class SMC: SMCPort {
    private var connection: io_connect_t = 0

    // Offsets into the 80-byte struct AppleSMC takes and returns.
    private enum Offset {
        static let key = 0, size = 28, type = 32, result = 40, command = 42, bytes = 48, end = 80
    }
    private enum Command {
        static let read: UInt8 = 5, write: UInt8 = 6, info: UInt8 = 9
    }

    public init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { throw SMCError(message: "The fan controller was not found.") }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else {
            throw SMCError(message: "The fan controller could not be opened.")
        }
    }

    deinit { IOServiceClose(connection) }

    public func number(_ key: String) throws -> Double {
        let info = try call(key, Command.info)
        let size = load(info, Offset.size), type = load(info, Offset.type)
        let bytes = try call(key, Command.read, size: size)[Offset.bytes...]
        switch (type, size) {
        case (Self.code("flt "), 4): return Double(Float(bitPattern: load(Array(bytes), 0)))
        case (Self.code("ui8 "), 1): return Double(bytes.first!)
        default: throw SMCError(message: "\(key) has an unexpected type.")
        }
    }

    public func write(_ key: String, _ bytes: [UInt8]) throws {
        _ = try call(key, Command.write, size: UInt32(bytes.count), bytes: bytes)
    }

    private func call(_ key: String, _ command: UInt8, size: UInt32 = 0, bytes: [UInt8] = []) throws -> [UInt8] {
        var input = [UInt8](repeating: 0, count: Offset.end)
        store(Self.code(key), in: &input, at: Offset.key)
        store(size, in: &input, at: Offset.size)
        input[Offset.command] = command
        input.replaceSubrange(Offset.bytes..<Offset.bytes + bytes.count, with: bytes)

        var output = [UInt8](repeating: 0, count: Offset.end)
        var outputSize = output.count
        let status = IOConnectCallStructMethod(connection, 2, input, input.count, &output, &outputSize)
        guard status == kIOReturnSuccess, output[Offset.result] == 0 else {
            throw SMCError(
                message: "\(key) failed (\(String(UInt32(bitPattern: status), radix: 16)), \(output[Offset.result])).",
                isMissingKey: status == kIOReturnSuccess && output[Offset.result] == 0x84)
        }
        return output
    }

    private static func code(_ string: String) -> UInt32 {
        string.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }

    private func load(_ buffer: [UInt8], _ offset: Int) -> UInt32 {
        buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private func store(_ value: UInt32, in buffer: inout [UInt8], at offset: Int) {
        buffer.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }
}
