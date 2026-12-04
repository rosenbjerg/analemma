import Testing
@testable import DimmerCore

private let validReply: [UInt8] = [0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x08, 0xc8]

@Test func getVCPPacket() {
    #expect(DDC.getVCPPacket(DDC.vcpLuminance) == [0x82, 0x01, 0x10, 0xAC])
}

@Test func setVCPPacket() {
    #expect(DDC.setVCPPacket(DDC.vcpLuminance, 42) == [0x84, 0x03, 0x10, 0x00, 0x2A, 0x82])
}

@Test func parseVCPReplyFromMonitor() throws {
    let (current, maximum) = try DDC.parseVCPReply(DDC.vcpLuminance, validReply)
    #expect(current == 8 && maximum == 100)
}

@Test func parseVCPReplyRejects() {
    let corruptions: [String: (inout [UInt8]) -> Void] = [
        "short": { $0.removeLast() },
        "bad checksum": { $0[10] ^= 1 },
        "other code": { $0[4] = 0x12; $0[10] ^= 0x10 ^ 0x12 },
        "unsupported": { $0[3] = 0x01; $0[10] ^= 0x01 },
        "zero maximum": { $0[7] = 0x00; $0[10] ^= 0x64 },
    ]
    for (name, corrupt) in corruptions {
        var reply = validReply
        corrupt(&reply)
        #expect(throws: DDCError.self, "\(name)") { try DDC.parseVCPReply(DDC.vcpLuminance, reply) }
    }
}

@Test(arguments: [
    (10, 20, 100, 11), (20, 10, 100, 19), (10, 12, 1000, 12), (12, 10, 1000, 10),
    (100, 0, 1000, 90), (5, 0, 1000, 0), (3, 4, 50, 4),
] as [(UInt16, UInt16, UInt16, UInt16)])
func stepTowardMovesOnePercentWithoutOvershooting(current: UInt16, target: UInt16, maximum: UInt16, want: UInt16) {
    #expect(stepToward(current, target, maximum) == want)
}

@Test func stepTowardDoesNotOverflowNearTheTop() {
    #expect(stepToward(65530, 65535, 65535) == 65535)
}
