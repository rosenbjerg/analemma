import Dispatch
import DimmerCore
import Foundation
import IOKit

public actor DDCDisplay {
    private let service: CFTypeRef
    private let queue = DispatchSerialQueue(label: "dk.analemma.ddc")

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init(uuid: String) throws(DDCError) {
        service = try openAVService(uuid: uuid)
    }

    public func getVCP(_ code: UInt8) throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        var lastError = DDCError.cannotOpen
        for attempt in 0..<3 {
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.02) }
            do {
                return try requestVCP(code)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    public func setVCP(_ code: UInt8, _ value: UInt16) throws(DDCError) {
        try send(DDC.setVCPPacket(code, value))
    }

    // Don't await between a request and its reply: another call on the actor would write to the monitor in between.
    private func requestVCP(_ code: UInt8) throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        try send(DDC.getVCPPacket(code))
        Thread.sleep(forTimeInterval: 0.05)
        return try DDC.parseVCPReply(code, try readI2C(DDC.replyLength))
    }

    private func send(_ packet: [UInt8]) throws(DDCError) {
        for _ in 0..<2 {
            Thread.sleep(forTimeInterval: 0.01)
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
    public func read() throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        try getVCP(DDC.vcpLuminance)
    }

    public func write(_ value: UInt16) throws(DDCError) {
        try setVCP(DDC.vcpLuminance, value)
    }
}
