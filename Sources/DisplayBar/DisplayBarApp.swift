import SwiftUI

@main
struct DisplayBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("DisplayBar", systemImage: "display") {
            PanelView()
                .environment(appDelegate.store)
                .environment(appDelegate.brightnessKeys)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView().environment(appDelegate.brightnessKeys)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = DisplayStore()
    private(set) lazy var brightnessKeys = BrightnessKeys(store: store)

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.start()
        brightnessKeys.start()
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["DISPLAYBAR_SNAPSHOT"] {
            Task { await snapshot(to: path) }
        }
        #endif
    }

    #if DEBUG
    /// Draws the panel and settings into PNGs and quits, for the README:
    ///
    ///     DISPLAYBAR_SNAPSHOT=/tmp/panel.png .build/debug/DisplayBar
    private func snapshot(to path: String) async {
        try? await Task.sleep(for: .seconds(3))
        await draw(PanelContents().environment(store), to: path)
        await draw(SettingsView().environment(brightnessKeys), to: path + "-settings.png")
        exit(0)
    }

    private func draw(_ content: some View, to path: String) async {
        let view = NSHostingView(rootView: content.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: .init(x: -5000, y: -5000), size: view.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        window.orderBack(nil)
        try? await Task.sleep(for: .seconds(1))
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
        window.close()
    }
    #endif
}
