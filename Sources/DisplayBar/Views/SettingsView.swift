import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(BrightnessKeys.self) private var keys
    @Environment(InputLanguage.self) private var language
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: { setOpensAtLogin($0) }))
            Toggle(isOn: Binding(get: { keys.isEnabled }, set: { keys.setEnabled($0) })) {
                Text("Brightness keys control external monitors")
                Text("Changes the monitor the pointer is on.")
            }
            Toggle(isOn: Binding(get: { language.isEnabled }, set: { language.setEnabled($0) })) {
                Text("Show input language in the menu bar icon")
                Text("The screen is filled while typing Korean.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        if isOn { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

enum SystemSettings {
    @MainActor
    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
}
