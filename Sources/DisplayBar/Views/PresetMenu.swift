import SwiftUI

/// Saved sets of resolutions, refresh rates and brightnesses, in a small menu
/// at the bottom of the panel.
struct PresetMenu: View {
    @Environment(DisplayStore.self) private var store
    let saveNew: () -> Void

    var body: some View {
        Menu {
            if !store.profiles.isEmpty {
                Section("Presets") {
                    ForEach(store.profiles) { profile in
                        // A toggle shows a check mark beside the one in use.
                        Toggle(profile.name, isOn: Binding(
                            get: { store.isInUse(profile) }, set: { _ in store.apply(profile) }
                        ))
                    }
                }
            }
            Button("Save Preset…", action: saveNew)
            if !store.profiles.isEmpty {
                Menu("Update") {
                    ForEach(store.profiles) { profile in
                        Button(profile.name) { store.saveProfile(named: profile.name) }
                    }
                }
                Menu("Delete") {
                    ForEach(store.profiles) { profile in
                        Button(profile.name, role: .destructive) { store.deleteProfile(profile) }
                    }
                }
            }
        } label: {
            Image(systemName: "bookmark")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Presets")
        .accessibilityLabel("Presets")
    }
}

/// Asks for a new preset's name.
struct PresetNameRow: View {
    @Environment(DisplayStore.self) private var store
    let done: () -> Void
    @State private var name = ""
    @FocusState private var isFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        HStack(spacing: 6) {
            TextField("Preset name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(save)
                .onExitCommand(perform: done)
            Button("Cancel", action: done)
            Button("Save", action: save).disabled(trimmedName.isEmpty)
        }
        .controlSize(.small)
        .onAppear { isFocused = true }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        store.saveProfile(named: trimmedName)
        done()
    }
}
