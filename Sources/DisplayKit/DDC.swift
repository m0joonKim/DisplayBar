import CoreGraphics
import Foundation
import IOKit

/// Talks to an external monitor over DDC/CI on Apple silicon.
///
/// macOS has no public API for this, so it uses the private IOAVService
/// functions of IOKit, looked up at run time.
public final class DDC: @unchecked Sendable {
    public static let brightness: UInt8 = 0x10

    private typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias EDIDFn = @convention(c) (CFTypeRef, UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
    private typealias I2CFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY),
              let pointer = dlsym(iokit, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private static let create = symbol("IOAVServiceCreateWithService", as: CreateFn.self)
    private static let copyEDID = symbol("IOAVServiceCopyEDID", as: EDIDFn.self)
    private static let readI2C = symbol("IOAVServiceReadI2C", as: I2CFn.self)
    private static let writeI2C = symbol("IOAVServiceWriteI2C", as: I2CFn.self)

    private let service: CFTypeRef
    private let lock = NSLock()

    /// Nil when the display is built in, or can't be told apart from another.
    public init?(display: CGDirectDisplayID) {
        guard CGDisplayIsBuiltin(display) == 0 else { return nil }
        let services = Self.externalServices()
        let matches = services.filter { Self.edid(of: $0).map { Self.matches($0, display) } ?? false }
        if matches.count == 1 {
            service = matches[0]
        } else if matches.isEmpty, services.count == 1, Self.externalDisplayCount() == 1 {
            service = services[0]
        } else {
            return nil
        }
    }

    // MARK: Values

    public func read(_ code: UInt8) -> (current: Int, max: Int)? {
        lock.withLock {
            for _ in 0..<4 {
                guard send([0x82, 0x01, code], seed: 0x6E) else { continue }
                usleep(50_000)
                var reply = [UInt8](repeating: 0, count: 11)
                guard let read = Self.readI2C,
                      read(service, 0x37, 0x51, &reply, UInt32(reply.count)) == kIOReturnSuccess,
                      reply.dropLast().reduce(0x50, ^) == reply[10],
                      reply[2] == 0x02, reply[3] == 0, reply[4] == code else { continue }
                let max = Int(reply[6]) << 8 | Int(reply[7])
                guard max > 0 else { return nil }
                return (Int(reply[8]) << 8 | Int(reply[9]), max)
            }
            return nil
        }
    }

    @discardableResult
    public func write(_ code: UInt8, _ value: Int) -> Bool {
        lock.withLock {
            let value = UInt16(clamping: value)
            return send([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)], seed: 0x6E ^ 0x51)
        }
    }

    private func send(_ body: [UInt8], seed: UInt8) -> Bool {
        guard let write = Self.writeI2C else { return false }
        var packet = body + [body.reduce(seed, ^)]
        usleep(10_000)
        return write(service, 0x37, 0x51, &packet, UInt32(packet.count)) == kIOReturnSuccess
    }

    // MARK: Finding the monitor

    private static func externalServices() -> [CFTypeRef] {
        guard let create else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var found: [CFTypeRef] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, nil, 0)?
                .takeRetainedValue() as? String
            if location == "External", let service = create(nil, entry)?.takeRetainedValue() {
                found.append(service)
            }
        }
        return found
    }

    private static func edid(of service: CFTypeRef) -> [UInt8]? {
        var data: Unmanaged<CFData>?
        guard let copyEDID, copyEDID(service, &data) == kIOReturnSuccess,
              let data = data?.takeRetainedValue() as Data?, data.count >= 128 else { return nil }
        return [UInt8](data)
    }

    private static func matches(_ edid: [UInt8], _ display: CGDirectDisplayID) -> Bool {
        let vendor = UInt32(edid[8]) << 8 | UInt32(edid[9])
        let product = UInt32(edid[11]) << 8 | UInt32(edid[10])
        let serial = (12...15).reversed().reduce(UInt32(0)) { $0 << 8 | UInt32(edid[$1]) }
        return vendor == CGDisplayVendorNumber(display)
            && product == CGDisplayModelNumber(display)
            && serial == CGDisplaySerialNumber(display)
    }

    private static func externalDisplayCount() -> Int {
        Display.onlineIDs.filter { CGDisplayIsBuiltin($0) == 0 }.count
    }
}
