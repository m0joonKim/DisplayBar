import SwiftUI

/// The panel that opens from the menu bar.
struct PanelView: View {
    @Environment(DisplayStore.self) private var store
    /// Whether the contents have settled in after the panel opened.
    @State private var isShown = false

    var body: some View {
        PanelContents()
            // Revealed from the top down, as in Ultrabar.
            .mask(alignment: .top) {
                Rectangle().scaleEffect(x: 1, y: isShown ? 1 : 0, anchor: .top)
            }
            .opacity(isShown ? 1 : 0.4)
            .background(PanelWindowEvents(
                onShow: {
                    store.reload()
                    store.updateBuiltinBrightness()
                    withAnimation(.smooth(duration: 0.4)) { isShown = true }
                },
                onHide: { isShown = false }
            ))
            .task(id: isShown) {
                while isShown, !Task.isCancelled {
                    store.updateBuiltinBrightness()
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
    }
}

struct PanelContents: View {
    @Environment(DisplayStore.self) private var store
    @State private var selectedID: DisplayItem.ID?

    /// The display picked in the tabs, or else the first external monitor.
    private var selected: DisplayItem? {
        store.items.first { $0.id == selectedID }
            ?? store.items.first { !$0.display.isBuiltin } ?? store.items.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let selected {
                if store.items.count > 1 {
                    DisplayTabs(items: store.items, selectedID: selected.id) { selectedID = $0 }
                }
                // Its own identity, so that a slider doesn't glide from one
                // display's value to another's.
                DisplaySection(item: selected).id(selected.id)
                Divider()
            }
            if store.items.count > 1 {
                if let selected, store.placedItems.count > 1 {
                    // A display that mirrors another is where that one is.
                    ArrangementMap(selectedID: selected.mirrorSource ?? selected.id) { selectedID = $0 }
                }
                if let selected { ArrangementRow(item: selected) }
                Divider()
            }
            PanelFooter()
        }
        .padding(14)
        .frame(width: 320)
    }
}

/// One tab per display, so that the panel stays short with many of them.
private struct DisplayTabs: View {
    let items: [DisplayItem]
    let selectedID: DisplayItem.ID
    let select: (DisplayItem.ID) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = item.id == selectedID
                Button { select(item.id) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.display.isBuiltin ? "laptopcomputer" : "display")
                            .font(.system(size: 15))
                            .frame(height: 18)
                        Text(verbatim: item.display.name)
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .background(
                        Color.primary.opacity(isSelected ? 0.14 : 0),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.display.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

/// Whose picture the display shows, its own or another's, and where to arrange
/// them all.
private struct ArrangementRow: View {
    @Environment(DisplayStore.self) private var store
    let item: DisplayItem

    var body: some View {
        HStack(spacing: 8) {
            SectionTitle("Mirror")
            Picker("Mirror", selection: Binding(get: { item.mirrorSource }, set: { store.setMirror(item, of: $0) })) {
                Text("Off").tag(CGDirectDisplayID?.none)
                ForEach(store.items.filter { $0.id != item.id && ($0.mirrorSource == nil || $0.id == item.mirrorSource) }) { other in
                    Text(verbatim: other.display.name).tag(Optional(other.id))
                }
            }
            .labelsHidden()
            .frame(maxWidth: 140)
            .help("Shows another display's picture on \(item.display.name).")
            Spacer(minLength: 0)
            // macOS's own map of the displays, to drag them into place.
            Button("Arrange…") { SystemSettings.open("com.apple.Displays-Settings.extension") }
        }
        .controlSize(.small)
    }
}

private struct PanelFooter: View {
    @Environment(DisplayStore.self) private var store
    @Environment(\.openSettings) private var openSettings
    @State private var isNamingPreset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .task(id: error) {
                        try? await Task.sleep(for: .seconds(5))
                        store.lastError = nil
                    }
            }
            if isNamingPreset {
                PresetNameRow { withAnimation(.snappy) { isNamingPreset = false } }
                    .transition(.unroll)
            }
            HStack(spacing: 10) {
                Button("Settings…") {
                    NSApp.activate()
                    openSettings()
                }
                PresetMenu { withAnimation(.snappy) { isNamingPreset = true } }
                Spacer()
                if store.canUndo {
                    Button { withAnimation(.snappy) { store.undo() } } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .foregroundStyle(Color.accentColor)
                    .transition(.opacity)
                    Spacer()
                }
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
    }
}
