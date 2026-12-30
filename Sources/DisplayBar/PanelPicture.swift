#if DEBUG
import AppKit

/// Takes the README's picture: the real panel, as macOS draws it, over a
/// picture of the desktop that hides any other windows. The terminal needs the
/// Screen Recording permission.
///
///     PANEL_PICTURE=/tmp/panel.png BACKDROP=/tmp/desktop.png .build/debug/<app>
@MainActor
enum PanelPicture {
    static var path: String? { ProcessInfo.processInfo.environment["PANEL_PICTURE"] }

    static func take(to path: String) async {
        let backdrop = ProcessInfo.processInfo.environment["BACKDROP"].flatMap { NSImage(contentsOfFile: $0) }
        let covers = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = .floating
            let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.wantsLayer = true
            view.layer?.contents = backdrop
            view.layer?.contentsGravity = .resizeAspectFill
            view.layer?.backgroundColor = NSColor.black.cgColor
            window.contentView = view
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
        try? await Task.sleep(for: .seconds(1))
        item?.performClick(nil)
        try? await Task.sleep(for: .seconds(2.5))
        if let panel, panel.isVisible, let screen = panel.screen, let main = NSScreen.screens.first {
            let frame = panel.frame, top = screen.frame.maxY
            // Up to the top of the menu bar, with some of the desktop around.
            let left = max(frame.minX - 22, screen.frame.minX), right = min(frame.maxX + 22, screen.frame.maxX)
            let area = CGRect(x: left, y: main.frame.maxY - top, width: right - left, height: top - frame.minY + 26)
            print("Panel \(frame) on \(screen.localizedName), taking \(area)")
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-R", [area.minX, area.minY, area.width, area.height].map { "\(Int($0))" }.joined(separator: ","), path]
            try? capture.run()
            capture.waitUntilExit()
        } else {
            print("The panel didn't open; item at \(String(describing: item?.window?.frame))")
        }
        covers.forEach { $0.close() }
        exit(0)
    }

    private static var panel: NSWindow? {
        NSApp.windows.first { NSStringFromClass(type(of: $0)).contains("MenuBarExtra") }
    }

    private static var item: NSStatusBarButton? {
        NSApp.windows.lazy.filter { NSStringFromClass(type(of: $0)).contains("StatusBarWindow") }
            .compactMap { $0.contentView.flatMap(button) }.first
    }

    private static func button(in view: NSView) -> NSStatusBarButton? {
        view as? NSStatusBarButton ?? view.subviews.lazy.compactMap(button).first
    }
}
#endif
