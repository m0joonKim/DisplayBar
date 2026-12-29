import SwiftUI

/// Tells when the panel's window comes on screen and leaves it, and gives the
/// window the system's fade as it opens and closes.
struct PanelWindowEvents: NSViewRepresentable {
    let onShow: () -> Void
    let onHide: () -> Void

    func makeNSView(context: Context) -> EventView {
        EventView()
    }

    func updateNSView(_ view: EventView, context: Context) {
        view.onShow = onShow
        view.onHide = onHide
    }

    final class EventView: NSView {
        var onShow: () -> Void = {}
        var onHide: () -> Void = {}
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            window.animationBehavior = .utilityWindow
            let center = NotificationCenter.default
            observers.append(center.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    if window.occlusionState.contains(.visible) {
                        self.placeUnderIcon()
                        self.onShow()
                    } else {
                        self.onHide()
                    }
                }
            })
            // The menu bar places the panel centered under its icon; it's
            // placed with its left edge at the icon's instead.
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.placeUnderIcon() }
                })
            }
            placeUnderIcon()
            if window.occlusionState.contains(.visible) {
                DispatchQueue.main.async { self.onShow() }
            }
        }


        /// Lines the panel's left edge up with the menu bar icon's, or, when
        /// the icon is too far right for that, puts it flush with the screen's
        /// right edge.
        private func placeUnderIcon() {
            guard let window, let screen = window.screen ?? NSScreen.main else { return }
            let bounds = screen.visibleFrame
            let icon = NSApp.windows.first {
                $0 !== window && NSStringFromClass(type(of: $0)).contains("StatusBarWindow") && $0.screen == screen
            }?.frame
            let rightmost = bounds.maxX - window.frame.width
            let x = max(bounds.minX, min(icon?.minX ?? rightmost, rightmost))
            guard abs(window.frame.minX - x) >= 0.5 else { return }
            window.setFrameOrigin(NSPoint(x: x, y: window.frame.minY))
        }
    }
}

