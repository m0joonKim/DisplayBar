import AppKit

/// The usual menu bar symbol, with its screen lit while typing Korean: solid,
/// with a gap that keeps the monitor's outline. There is no such system
/// symbol, so the inside is painted in. The empty one
/// is drawn the same way, so that the icon doesn't move between the two.
@MainActor
enum MenuBarIcon {
    static let symbol = "display"
    static let empty = draw(filled: false)
    static let filled = draw(filled: true)

    private static func draw(filled: Bool) -> NSImage {
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) else { return NSImage() }
        let size = base.size
        let image = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            if filled {
                // The inside of the outline, measured on the 19×15 symbol.
                let inside = NSRect(x: 2.55 / 19 * size.width, y: 4.35 / 15 * size.height,
                                    width: 13.35 / 19 * size.width, height: 8.6 / 15 * size.height)
                inside.fill(using: .clear)
                NSColor.black.set()
                NSBezierPath(roundedRect: inside.insetBy(dx: 1, dy: 1), xRadius: 0.6, yRadius: 0.6).fill()
            }
            return true
        }
        image.alignmentRect = base.alignmentRect
        image.isTemplate = true
        image.accessibilityDescription = filled ? "DisplayBar, Korean input" : "DisplayBar"
        return image
    }
}
