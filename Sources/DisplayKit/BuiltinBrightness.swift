import CoreGraphics
import Foundation

/// The backlight of the Mac's own screen, the one the brightness keys change.
///
/// macOS has no public API for this either, so it uses the private
/// DisplayServices framework, looked up at run time.
public enum BuiltinBrightness {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY), let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private static let getBrightness = symbol("DisplayServicesGetBrightness", as: GetFn.self)
    private static let setBrightness = symbol("DisplayServicesSetBrightness", as: SetFn.self)

    /// From 0 to 1.
    public static func read(_ display: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard let getBrightness, getBrightness(display, &value) == 0 else { return nil }
        return Double(value)
    }

    @discardableResult
    public static func write(_ value: Double, to display: CGDirectDisplayID) -> Bool {
        guard let setBrightness else { return false }
        return setBrightness(display, Float(min(max(value, 0), 1))) == 0
    }
}
