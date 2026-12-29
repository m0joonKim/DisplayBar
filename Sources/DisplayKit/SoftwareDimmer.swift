import CoreGraphics

/// Dims a display by scaling its gamma tables, for monitors without DDC.
/// The backlight stays as it is. macOS undoes it when the process exits.
@MainActor
public final class SoftwareDimmer {
    private typealias Table = [CGGammaValue]
    /// Each display's own calibrated tables, read before the first change.
    private var originals: [CGDirectDisplayID: (Table, Table, Table)] = [:]

    public init() {}

    @discardableResult
    public func setLevel(_ level: Double, on display: CGDirectDisplayID) -> Bool {
        if originals[display] == nil {
            if level >= 1 { return true }
            guard let tables = Self.tables(of: display) else { return false }
            originals[display] = tables
        }
        guard let (red, green, blue) = originals[display] else { return false }
        let scale = CGGammaValue(min(max(level, 0.1), 1))
        return CGSetDisplayTransferByTable(display, UInt32(red.count), red.map { $0 * scale },
                                           green.map { $0 * scale }, blue.map { $0 * scale }) == .success
    }

    /// Forgets displays that were unplugged; their IDs may be reused.
    public func keepOnly(_ displays: [CGDirectDisplayID]) {
        originals = originals.filter { displays.contains($0.key) }
    }

    /// The brightest value the display is set to output, from 0 to 1.
    public static func peak(of display: CGDirectDisplayID) -> Double? {
        tables(of: display)?.1.max().map(Double.init)
    }

    private static func tables(of display: CGDirectDisplayID) -> (Table, Table, Table)? {
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 0 else { return nil }
        var r = Table(repeating: 0, count: Int(capacity)), g = r, b = r
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &r, &g, &b, &count) == .success, count > 0
        else { return nil }
        let n = Int(count)
        return (Table(r.prefix(n)), Table(g.prefix(n)), Table(b.prefix(n)))
    }
}
