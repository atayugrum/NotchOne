import CoreGraphics
import Darwin
import Foundation
import IOKit

/// I2C to an external display through the private IOAVService API (Apple Silicon).
/// Symbols are looked up at runtime; without them there's simply no DDC.
///
/// Every call blocks for tens of milliseconds: use it from `DDCPort`'s queue only.
final class DDCChannel: @unchecked Sendable {
    private typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    private struct Symbols: @unchecked Sendable {
        let create: Create
        let read: Transfer
        let write: Transfer
    }

    private static let symbols: Symbols? = {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let create = dlsym(handle, "IOAVServiceCreateWithService"),
              let read = dlsym(handle, "IOAVServiceReadI2C"),
              let write = dlsym(handle, "IOAVServiceWriteI2C") else { return nil }
        return Symbols(
            create: unsafeBitCast(create, to: Create.self),
            read: unsafeBitCast(read, to: Transfer.self),
            write: unsafeBitCast(write, to: Transfer.self)
        )
    }()

    private static let slaveAddress: UInt32 = 0x37
    private static let attempts = 4

    private let service: CFTypeRef
    private let symbols: Symbols

    private init(service: CFTypeRef, symbols: Symbols) {
        self.service = service
        self.symbols = symbols
    }

    func read(_ code: UInt8) -> VCPValue? {
        var request = DDCPacket.getVCP(code)
        for _ in 0..<Self.attempts {
            // Monitors often drop the first request after idling, so it's sent twice.
            for _ in 0..<2 {
                usleep(10_000)
                _ = transfer(symbols.write, &request)
            }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: DDCPacket.replyLength)
            if transfer(symbols.read, &reply), let value = DDCPacket.parseReply(reply, code: code) {
                return value
            }
            usleep(20_000)
        }
        return nil
    }

    @discardableResult
    func write(_ code: UInt8, value: UInt16) -> Bool {
        var packet = DDCPacket.setVCP(code, value: value)
        var sent = false
        for _ in 0..<2 {
            usleep(10_000)
            sent = transfer(symbols.write, &packet) || sent
        }
        return sent
    }

    private func transfer(_ function: Transfer, _ bytes: inout [UInt8]) -> Bool {
        let count = UInt32(bytes.count)
        return bytes.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress else { return false }
            return function(service, Self.slaveAddress, UInt32(DDCPacket.hostAddress), base, count) == kIOReturnSuccess
        }
    }

    // MARK: - Discovery

    /// An external display's AV service, with the EDID identity used to find its CGDisplay.
    struct Endpoint: Sendable {
        let vendor: UInt32
        let model: UInt32
        let serial: UInt32
        let name: String
        let channel: DDCChannel

        func matches(_ display: CGDirectDisplayID) -> Bool {
            CGDisplayVendorNumber(display) == vendor
                && CGDisplayModelNumber(display) == model
                && CGDisplaySerialNumber(display) == serial
        }
    }

    /// Walks the I/O registry in order: each external framebuffer (`IOMobileFramebufferShim`
    /// or `AppleCLCD2`) carries the EDID attributes, and the next external
    /// `DCPAVServiceProxy` below it is that display's AV service.
    static func endpoints() -> [Endpoint] {
        guard let symbols else { return [] }
        var iterator = io_iterator_t()
        guard IORegistryCreateIterator(
            kIOMainPortDefault, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator
        ) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var attributes: [String: Any]?
        var found: [Endpoint] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            switch name(of: entry) {
            case "IOMobileFramebufferShim", "AppleCLCD2":
                let display = property(entry, "DisplayAttributes") as? [String: Any]
                attributes = display?["ProductAttributes"] as? [String: Any]
            case "DCPAVServiceProxy":
                guard property(entry, "Location") as? String == "External",
                      let product = attributes,
                      let service = symbols.create(kCFAllocatorDefault, entry)?.takeRetainedValue()
                else { continue }
                attributes = nil
                found.append(Endpoint(
                    vendor: (product["LegacyManufacturerID"] as? NSNumber)?.uint32Value ?? 0,
                    model: (product["ProductID"] as? NSNumber)?.uint32Value ?? 0,
                    serial: (product["SerialNumber"] as? NSNumber)?.uint32Value ?? 0,
                    name: product["ProductName"] as? String ?? "",
                    channel: DDCChannel(service: service, symbols: symbols)
                ))
            default:
                break
            }
        }
        return found
    }

    private static func name(of entry: io_registry_entry_t) -> String {
        var buffer = [CChar](repeating: 0, count: 128)
        guard IORegistryEntryGetName(entry, &buffer) == KERN_SUCCESS else { return "" }
        return String(cString: buffer)
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
