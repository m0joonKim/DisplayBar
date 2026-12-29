import AppKit
import CoreGraphics

public struct DisplayMode: Identifiable, Equatable {
    let cg: CGDisplayMode

    public var id: Int32 { cg.ioDisplayModeID }
    public var width: Int { cg.width }
    public var height: Int { cg.height }
    public var pixelWidth: Int { cg.pixelWidth }
    public var pixelHeight: Int { cg.pixelHeight }
    public var refreshRate: Double { cg.refreshRate }
    public var isHiDPI: Bool { cg.pixelWidth > cg.width }
    /// The refresh rate as it's shown: 59.94 counts as 60.
    public var hertz: Int { Int(refreshRate.rounded()) }

    /// Whether they show as much, whatever their sharpness and refresh rate.
    public func hasSameSize(as other: DisplayMode) -> Bool {
        width == other.width && height == other.height
    }

    /// The longer side in points, whichever way the display is turned.
    var longSide: Int { max(width, height) }
    /// kDisplayModeNativeFlag from IOGraphicsTypes.h: the panel's own pixels.
    var isNative: Bool { cg.ioFlags & 0x0200_0000 != 0 }

    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

public struct DisplayError: LocalizedError {
    public let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

public struct Display: Identifiable, Sendable {
    public let id: CGDirectDisplayID
    public let name: String
    public var isBuiltin: Bool { CGDisplayIsBuiltin(id) != 0 }

    static var onlineIDs: [CGDirectDisplayID] {
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        guard CGGetOnlineDisplayList(32, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    public static func all() -> [Display] {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return onlineIDs.map { id in
            // Shorter than macOS's "Built-in Retina Display".
            if CGDisplayIsBuiltin(id) != 0 { return Display(id: id, name: "This Mac") }
            let screen = NSScreen.screens.first {
                ($0.deviceDescription[key] as? NSNumber)?.uint32Value == id
            }
            // A display that mirrors another isn't a screen and has no name;
            // the last one it had is used.
            let nameKey = "name.\(storageKey(of: id))"
            let saved = UserDefaults.standard.string(forKey: nameKey)
            if let name = screen?.localizedName, name != saved, CGDisplayIsInMirrorSet(id) == 0 {
                UserDefaults.standard.set(name, forKey: nameKey)
                return Display(id: id, name: name)
            }
            return Display(id: id, name: saved ?? "Display \(id)")
        }
    }

    public var currentMode: DisplayMode? { CGDisplayCopyDisplayMode(id).map(DisplayMode.init) }

    /// Every mode macOS will accept for the desktop, hidden ones included.
    public var allModes: [DisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return modes.filter { $0.isUsableForDesktopGUI() }.map(DisplayMode.init)
    }

    /// The panel's real pixel size. The physical size in the EDID is not used:
    /// some monitors (ZEUSLAP) report 16:9 centimetres for a 16:10 panel.
    public var nativePixels: (width: Int, height: Int)? {
        allModes.filter { $0.isNative }
            .max { $0.pixelWidth * $0.pixelHeight < $1.pixelWidth * $1.pixelHeight }
            .map { ($0.pixelWidth, $0.pixelHeight) }
    }

    /// Modes that fill the panel without stretching or black bars, one per
    /// size: the highest refresh rate, smallest size first.
    public func undistortedModes(hiDPIOnly: Bool = true) -> [DisplayMode] {
        guard let native = nativePixels else { return [] }
        let ratio = Double(native.width) / Double(native.height)
        var best: [String: DisplayMode] = [:]
        for mode in allModes where !hiDPIOnly || mode.isHiDPI {
            // Half a percent allows for sizes rounded to whole points.
            let modeRatio = Double(mode.width) / Double(mode.height)
            guard abs(modeRatio / ratio - 1) < 0.005 else { continue }
            let key = "\(mode.width)x\(mode.height)\(mode.isHiDPI)"
            if let other = best[key], other.refreshRate >= mode.refreshRate { continue }
            best[key] = mode
        }
        return best.values.sorted { ($0.width, $0.pixelWidth) < ($1.width, $1.pixelWidth) }
    }

    /// The mode at each refresh rate a size has, fastest first. Where HiDPI
    /// can't go as fast as plain modes, the plain ones fill in.
    public func refreshRates(for size: DisplayMode) -> [DisplayMode] {
        Self.refreshRates(for: size, in: allModes)
    }

    /// Every rate that at least one of the sizes has, fastest first.
    public func refreshRates(ofAny sizes: [DisplayMode]) -> [Int] {
        let all = allModes
        return Set(sizes.flatMap { Self.refreshRates(for: $0, in: all).map(\.hertz) }).sorted(by: >)
    }

    private static func refreshRates(for size: DisplayMode, in all: [DisplayMode]) -> [DisplayMode] {
        let modes = all.filter { $0.hasSameSize(as: size) }
        let fastest = modes.map(\.hertz).max()
        let needsPlain = !modes.contains { $0.isHiDPI && $0.hertz == fastest }
        var byRate: [Int: DisplayMode] = [:]
        for mode in modes where mode.isHiDPI || needsPlain {
            // Keeps HiDPI over plain, then 60 over 59.94.
            if let known = byRate[mode.hertz],
               (known.isHiDPI ? 1 : 0, known.refreshRate) >= (mode.isHiDPI ? 1 : 0, mode.refreshRate) { continue }
            byRate[mode.hertz] = mode
        }
        return byRate.values.sorted { $0.refreshRate > $1.refreshRate }
    }

    /// What the app offers: sharp modes of the panel's shape. Panels too coarse
    /// for HiDPI alone also get plain modes, one per size.
    public var offeredModes: [DisplayMode] {
        guard let native = nativePixels else { return [] }
        let nativeSide = max(native.width, native.height)
        let modes = undistortedModes(hiDPIOnly: nativeSide >= 2880)
        var bySize: [Int: DisplayMode] = [:]
        for mode in modes where mode.longSide >= 1000 && mode.longSide <= nativeSide {
            // HiDPI sorts last, so it wins over the plain mode of its size,
            // unless it's slower: some monitors only take it at 50 or 60 Hz.
            if let plain = bySize[mode.width], plain.hertz > mode.hertz { continue }
            bySize[mode.width] = mode
        }
        return bySize.values.sorted { $0.width < $1.width }
    }

    /// The sharpest offered mode: one that lands exactly on the panel's pixels,
    /// nothing scaled. On fine panels that's the HiDPI one of half the size.
    public func sharpest(of modes: [DisplayMode]) -> DisplayMode? {
        guard let native = nativePixels else { return nil }
        let exact = modes.filter { $0.pixelWidth == native.width && $0.pixelHeight == native.height }
        return exact.first { $0.isHiDPI } ?? exact.first
    }

    /// A handful of the offered modes, spread around the panel's natural size.
    public func presets(from modes: [DisplayMode]) -> [DisplayMode] {
        guard modes.count > 8, let native = nativePixels else { return modes }
        let nativeSide = max(native.width, native.height)
        let factors = nativeSide >= 2880
            ? [0.375, 0.4375, 0.5, 0.5833, 0.6667, 0.75] : [0.5, 0.625, 0.75, 0.875, 1]
        var result: [DisplayMode] = []
        for factor in factors {
            let target = Double(nativeSide) * factor
            guard let nearest = modes.min(by: {
                abs(Double($0.longSide) - target) < abs(Double($1.longSide) - target)
            }), !result.contains(nearest) else { continue }
            result.append(nearest)
        }
        return result
    }

    /// Identifies the monitor across reconnections.
    public var storageKey: String { Self.storageKey(of: id) }

    public var rotation: Int { Int(CGDisplayRotation(id)) }
    /// Where it stands beside the other displays, in points.
    public var frame: CGRect { CGDisplayBounds(id) }
    public var isMain: Bool { CGDisplayIsMain(id) != 0 }

    static func storageKey(of id: CGDirectDisplayID) -> String {
        "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
    }

    /// `permanently: false` lasts until logout, for changes still to be confirmed.
    public func setMode(_ mode: DisplayMode, permanently: Bool) throws {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            throw DisplayError("Couldn't change the display settings.")
        }
        guard CGConfigureDisplayWithDisplayMode(config, id, mode.cg, nil) == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayError("This resolution can't be used.")
        }
        let result = CGCompleteDisplayConfiguration(config, permanently ? .permanently : .forSession)
        guard result == .success else {
            throw DisplayError("Couldn't change the resolution (\(result.rawValue)).")
        }
    }
}
