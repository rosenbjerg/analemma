import ColorSync
import CoreGraphics
import DimmerCore
import Foundation
import IOKit

@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOAVServiceReadI2C")
func IOAVServiceReadI2C(_ service: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn

@_silgen_name("IOAVServiceWriteI2C")
func IOAVServiceWriteI2C(_ service: CFTypeRef, _ chip: UInt32, _ address: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn

public struct OnlineDisplay: Equatable, Sendable {
    public var id: CGDirectDisplayID
    public var uuid: String
    public var isBuiltin: Bool
}

public func onlineDisplays() -> [OnlineDisplay] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
    return ids.prefix(Int(count)).compactMap { id in
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(kCFAllocatorDefault, uuid) as String? else { return nil }
        return OnlineDisplay(id: id, uuid: string, isBuiltin: CGDisplayIsBuiltin(id) != 0)
    }
}

func openAVService(uuid: String) throws(DDCError) -> CFTypeRef {
    guard let display = onlineDisplays().first(where: { $0.uuid.caseInsensitiveCompare(uuid) == .orderedSame }) else {
        throw .notConnected
    }
    guard let framebuffer = framebufferName(
        vendor: CGDisplayVendorNumber(display.id),
        model: CGDisplayModelNumber(display.id),
        serial: CGDisplaySerialNumber(display.id)) else { throw .noFramebuffer }
    guard let service = avService(under: framebuffer) else { throw .noAVService }
    defer { IOObjectRelease(service) }
    guard let avService = IOAVServiceCreateWithService(kCFAllocatorDefault, service) else { throw .cannotOpen }
    return avService.takeRetainedValue()
}

private func framebufferName(vendor: UInt32, model: UInt32, serial: UInt32) -> String? {
    services(matching: "IOMobileFramebufferShim") { framebuffer in
        guard let attributes = IORegistryEntryCreateCFProperty(framebuffer, "DisplayAttributes" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any],
              let product = attributes["ProductAttributes"] as? [String: Any],
              number(product["LegacyManufacturerID"]) == Int64(vendor),
              number(product["ProductID"]) == Int64(model),
              number(product["SerialNumber"]) == Int64(serial),
              let parent = parentName(framebuffer) else { return nil }
        return String(parent.prefix { $0 != "@" })
    }
}

private func avService(under framebuffer: String) -> io_service_t? {
    var found: io_service_t?
    _ = services(matching: "DCPAVServiceProxy") { service -> Bool? in
        guard parentName(service)?.hasPrefix(framebuffer + ":") == true else { return nil }
        IOObjectRetain(service)
        found = service
        return true
    }
    return found
}

private func services<T>(matching className: String, _ match: (io_service_t) -> T?) -> T? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else { return nil }
    defer { IOObjectRelease(iterator) }
    while case let service = IOIteratorNext(iterator), service != 0 {
        defer { IOObjectRelease(service) }
        if let result = match(service) { return result }
    }
    return nil
}

private func parentName(_ entry: io_registry_entry_t) -> String? {
    var parent: io_registry_entry_t = 0
    guard IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS else { return nil }
    defer { IOObjectRelease(parent) }
    var name = [CChar](repeating: 0, count: 128)
    guard IORegistryEntryGetName(parent, &name) == KERN_SUCCESS else { return nil }
    return String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
}

private func number(_ value: Any?) -> Int64? {
    (value as? NSNumber)?.int64Value
}
