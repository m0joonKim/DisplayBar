import AppKit
import Carbon
import Observation

/// Follows the keyboard's input source, for the menu bar icon.
@MainActor @Observable
final class InputLanguage: NSObject {
    /// Always false while the icon doesn't show the language.
    private(set) var isKorean = false
    private(set) var isEnabled = UserDefaults.standard.bool(forKey: InputLanguage.key)

    private static let key = "showsInputLanguage"

    func start() {
        // Once the app has been active and left, macOS holds these back from
        // it unless they are asked for immediately.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(inputSourceChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)
        refresh()
    }

    func setEnabled(_ isOn: Bool) {
        isEnabled = isOn
        UserDefaults.standard.set(isOn, forKey: Self.key)
        refresh()
    }

    @objc private func inputSourceChanged() { refresh() }

    private func refresh() {
        let current = isEnabled && Self.currentIsKorean()
        if isKorean != current { isKorean = current }
    }

    private static func currentIsKorean() -> Bool {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
              let languages = Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String]
        else { return false }
        return languages.first == "ko"
    }
}
