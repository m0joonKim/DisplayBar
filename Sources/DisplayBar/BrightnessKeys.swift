import AppKit
import Observation
import SwiftUI

/// Sends the keyboard's brightness keys to the external monitor the pointer
/// is on. Over the Mac's own screen, macOS handles them as usual.
@MainActor @Observable
final class BrightnessKeys {
    private(set) var isEnabled = UserDefaults.standard.bool(forKey: "brightnessKeys")
    @ObservationIgnored private let store: DisplayStore
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private let hud = BrightnessHUD()

    init(store: DisplayStore) { self.store = store }

    func start() {
        guard isEnabled else { return }
        // Later launches wait quietly; turning the setting on asks again.
        if !UserDefaults.standard.bool(forKey: Self.askedKey) { askForPermission() }
        waitForPermission()
    }

    func setEnabled(_ isOn: Bool) {
        isEnabled = isOn
        UserDefaults.standard.set(isOn, forKey: "brightnessKeys")
        if isOn {
            askForPermission()
            waitForPermission()
        } else {
            waiting?.cancel()
            if let tap { CFMachPortInvalidate(tap) }
            tap = nil
        }
    }

    /// Shows macOS's own prompt if the permission isn't given yet.
    private func askForPermission() {
        UserDefaults.standard.set(true, forKey: Self.askedKey)
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private static let askedKey = "askedForAccessibility"

    private func waitForPermission() {
        waiting?.cancel()
        waiting = Task {
            while !Task.isCancelled {
                if AXIsProcessTrusted(), watch() { return }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func watch() -> Bool {
        guard tap == nil else { return true }
        // Media keys arrive as system-defined events (14); some keyboards send
        // brightness as ordinary key presses instead.
        let mask = CGEventMask(1 << 14 | 1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let keys = Unmanaged<BrightnessKeys>.fromOpaque(info).takeUnretainedValue()
                // The tap runs on the main run loop.
                let isHandled = MainActor.assumeIsolated { keys.handle(type, event) }
                return isHandled ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        self.tap = tap
        return true
    }

    /// Returns whether the event was a brightness key meant for a monitor.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let (up, isDown) = Self.brightnessKey(type, event) else { return false }
        var display: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(event.location, 1, &display, &count) == .success, count > 0,
              let item = store.items.first(where: { $0.id == display }),
              !item.display.isBuiltin, item.hasBrightness else { return false }
        if isDown { press(up: up, on: display) }
        return true
    }

    func press(up: Bool, on display: CGDirectDisplayID) {
        guard let value = store.stepBrightness(up: up, on: display) else { return }
        hud.show(value, on: display)
    }

    private static func brightnessKey(_ type: CGEventType, _ event: CGEvent) -> (up: Bool, isDown: Bool)? {
        if type == .keyDown {
            switch event.getIntegerValueField(.keyboardEventKeycode) {
            case 144: return (true, true)
            case 145: return (false, true)
            default: return nil
            }
        }
        guard type.rawValue == 14, let event = NSEvent(cgEvent: event), event.subtype.rawValue == 8 else { return nil }
        let isDown = (event.data1 & 0xFF00) >> 8 == 0x0A
        // NX_KEYTYPE_BRIGHTNESS_UP and _DOWN from IOKit's ev_keymap.h.
        switch (event.data1 & 0xFFFF_0000) >> 16 {
        case 2: return (true, isDown)
        case 3: return (false, isDown)
        default: return nil
        }
    }
}

/// A small brightness bar at the top of the monitor being changed.
@MainActor
private final class BrightnessHUD {
    private var window: NSPanel?
    private var hiding: Task<Void, Never>?

    func show(_ value: Double, on display: CGDirectDisplayID) {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[key] as? NSNumber)?.uint32Value == display
        }) else { return }
        let window = window ?? makeWindow()
        self.window = window
        window.contentView = NSHostingView(rootView: BrightnessBar(value: value))
        let size = NSSize(width: 240, height: 44)
        window.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2,
                               y: screen.visibleFrame.maxY - size.height - 12,
                               width: size.width, height: size.height), display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()
        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                window.animator().alphaValue = 0
            }
            if !Task.isCancelled { window.orderOut(nil) }
        }
    }

    private func makeWindow() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return panel
    }
}

private struct BrightnessBar: View {
    let value: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sun.max.fill")
            Capsule().fill(Color.primary.opacity(0.2))
                .overlay(alignment: .leading) {
                    GeometryReader { Capsule().fill(Color.primary).frame(width: $0.size.width * value) }
                }
                .frame(height: 6)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: Capsule())
    }
}
