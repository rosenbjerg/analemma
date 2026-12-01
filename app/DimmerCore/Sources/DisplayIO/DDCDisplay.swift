import DimmerCore
import Foundation
import IOKit

public actor DDCDisplay {
    private let service: CFTypeRef

    public init(uuid: String) throws(DDCError) {
        service = try openAVService(uuid: uuid)
    }

    public func getVCP(_ code: UInt8) async throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        var lastError = DDCError.cannotOpen
        for attempt in 0..<3 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(20)) }
            do {
                return try await requestVCP(code)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    public func setVCP(_ code: UInt8, _ value: UInt16) async throws(DDCError) {
        try await send(DDC.setVCPPacket(code, value))
    }

    private func requestVCP(_ code: UInt8) async throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        try await send(DDC.getVCPPacket(code))
        try? await Task.sleep(for: .milliseconds(50))
        return try DDC.parseVCPReply(code, try readI2C(DDC.replyLength))
    }

    private func send(_ packet: [UInt8]) async throws(DDCError) {
        for _ in 0..<2 {
            try? await Task.sleep(for: .milliseconds(10))
            try writeI2C(packet)
        }
    }

    private func writeI2C(_ packet: [UInt8]) throws(DDCError) {
        var data = packet
        let result = data.withUnsafeMutableBytes {
            IOAVServiceWriteI2C(service, DDC.chipAddress, UInt32(DDC.hostAddress), $0.baseAddress!, UInt32($0.count))
        }
        guard result == kIOReturnSuccess else { throw .writeFailed(result) }
    }

    private func readI2C(_ length: Int) throws(DDCError) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: length)
        let result = data.withUnsafeMutableBytes {
            IOAVServiceReadI2C(service, DDC.chipAddress, UInt32(DDC.hostAddress), $0.baseAddress!, UInt32($0.count))
        }
        guard result == kIOReturnSuccess else { throw .readFailed(result) }
        return data
    }
}

extension DDCDisplay: BrightnessDevice {
    public func read() async throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        try await getVCP(DDC.vcpLuminance)
    }

    public func write(_ value: UInt16) async throws(DDCError) {
        try await setVCP(DDC.vcpLuminance, value)
    }
}
