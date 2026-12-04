public enum DDC {
    public static let vcpLuminance: UInt8 = 0x10
    public static let chipAddress: UInt32 = 0x37
    public static let hostAddress: UInt8 = 0x51
    public static let replyLength = 11

    static let replyAddress: UInt8 = 0x50
    static let displayAddress: UInt8 = 0x6E

    public static func getVCPPacket(_ code: UInt8) -> [UInt8] {
        withChecksum([0x82, 0x01, code])
    }

    public static func setVCPPacket(_ code: UInt8, _ value: UInt16) -> [UInt8] {
        withChecksum([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    public static func parseVCPReply(_ code: UInt8, _ reply: [UInt8]) throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        guard reply.count == replyLength else { throw .replyLength(reply.count) }
        guard xor(replyAddress, reply.dropLast()) == reply[replyLength - 1] else { throw .badChecksum(reply) }
        guard reply[2] == 0x02, reply[4] == code else { throw .unexpectedReply(reply) }
        guard reply[3] == 0 else { throw .unsupportedCode(code) }
        let maximum = UInt16(reply[6]) << 8 | UInt16(reply[7])
        guard maximum != 0 else { throw .zeroMaximum(code) }
        return (UInt16(reply[8]) << 8 | UInt16(reply[9]), maximum)
    }

    private static func withChecksum(_ packet: [UInt8]) -> [UInt8] {
        packet + [xor(displayAddress ^ hostAddress, packet[...])]
    }

    private static func xor(_ seed: UInt8, _ data: ArraySlice<UInt8>) -> UInt8 {
        data.reduce(seed, ^)
    }
}

public enum DDCError: Error, Equatable, CustomStringConvertible {
    case notConnected
    case noFramebuffer
    case noAVService
    case cannotOpen
    case writeFailed(Int32)
    case readFailed(Int32)
    case replyLength(Int)
    case badChecksum([UInt8])
    case unexpectedReply([UInt8])
    case unsupportedCode(UInt8)
    case zeroMaximum(UInt8)

    public var description: String {
        switch self {
        case .notConnected: "display is not connected"
        case .noFramebuffer: "no framebuffer matches the display"
        case .noAVService: "display has no DDC service"
        case .cannotOpen: "cannot open the display's DDC service"
        case .writeFailed(let r): "DDC write failed: \(hex(UInt32(bitPattern: r)))"
        case .readFailed(let r): "DDC read failed: \(hex(UInt32(bitPattern: r)))"
        case .replyLength(let n): "DDC reply has \(n) bytes, want \(DDC.replyLength)"
        case .badChecksum(let reply): "DDC reply has a bad checksum: \(bytes(reply))"
        case .unexpectedReply(let reply): "unexpected DDC reply: \(bytes(reply))"
        case .unsupportedCode(let code): "display does not support VCP code \(hex(code))"
        case .zeroMaximum(let code): "display reports a maximum of 0 for VCP code \(hex(code))"
        }
    }
}

private func hex(_ value: some BinaryInteger) -> String { "0x" + String(value, radix: 16) }
private func bytes(_ data: [UInt8]) -> String {
    data.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined(separator: " ")
}
