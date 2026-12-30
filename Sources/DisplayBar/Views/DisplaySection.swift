import DisplayKit
import SwiftUI

/// One display: its name, resolution, refresh rate, brightness and rotation, all in sight.
struct DisplaySection: View {
    @Environment(DisplayStore.self) private var store
    let item: DisplayItem

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            presets
            if item.modes.count > item.presets.count {
                ResolutionRow(item: item)
            }
            if item.allRates.count > 1 {
                HStack(spacing: 4) {
                    SectionTitle("Refresh Rate")
                    Spacer(minLength: 8)
                    ForEach(item.allRates, id: \.self) { hertz in
                        let mode = item.rates.first { $0.hertz == hertz }
                        RateButton(
                            hertz: hertz,
                            isSelected: hertz == item.current?.hertz,
                            isBest: mode != nil && mode == item.rates.first,
                            note: note(for: mode)
                        ) {
                            if let mode { withAnimation(.snappy) { store.setRate(mode, on: item) } }
                        }
                        .disabled(mode == nil)
                        .opacity(mode == nil ? 0.3 : 1)
                    }
                }
            }
            if item.hasBrightness {
                BrightnessRow(item: item)
            }
            if item.canRotate {
                HStack(alignment: .top, spacing: 6) {
                    // Level with the icons, not with the degrees under them.
                    SectionTitle("Rotation").frame(height: 30)
                    Spacer(minLength: 8)
                    ForEach([0, 90, 180, 270], id: \.self) { degrees in
                        RotationButton(degrees: degrees, isSelected: degrees == item.rotation) {
                            store.rotate(item, to: degrees)
                        }
                    }
                }
            }
        }
    }

    private func note(for mode: DisplayMode?) -> String {
        guard let mode else { return ", not available at this resolution" }
        let isSharper = mode.isHiDPI && item.rates.contains { !$0.isHiDPI }
        return isSharper ? ", sharper" : ""
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: item.display.isBuiltin ? "laptopcomputer" : "display")
                .font(.title2)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.display.name).font(.headline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if store.placedItems.count > 1, item.mirrorSource == nil {
                if item.isMain {
                    Text("Main").font(.caption).foregroundStyle(.secondary)
                } else {
                    Button("Make Main") { store.makeMain(item) }
                        .controlSize(.small)
                }
            }
        }
    }

    private var subtitle: String {
        guard let mode = item.current else { return "" }
        return "\(mode.width) × \(mode.height) · \(mode.hertz)Hz"
    }

    private var presets: some View {
        HStack(alignment: .top, spacing: 2) {
            ForEach(Array(item.presets.enumerated()), id: \.element.id) { index, mode in
                PresetButton(
                    mode: mode,
                    // Bigger letters for modes that make everything bigger.
                    letterSize: 20 - 10 * CGFloat(index) / CGFloat(max(item.presets.count - 1, 1)),
                    isSelected: item.current?.hasSameSize(as: mode) == true,
                    isBest: mode == item.sharpest
                ) {
                    withAnimation(.snappy) { store.setSize(mode, on: item) }
                }
            }
        }
    }
}

private struct PresetButton: View {
    let mode: DisplayMode
    let letterSize: CGFloat
    let isSelected: Bool
    let isBest: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(verbatim: "A")
                    .font(.system(size: letterSize, weight: .medium, design: .rounded))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .background(isSelected ? Color.accentColor : Color.primary.opacity(0.1), in: Circle())
                    .overlay(alignment: .topTrailing) { if isBest { BestStar() } }
                Text(verbatim: "\(mode.width)")
                    .font(.caption)
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isBest ? Text(verbatim: "\(mode.width) × \(mode.height), sharpest") : Text(verbatim: "\(mode.width) × \(mode.height)"))
        .accessibilityLabel(Text(verbatim: "\(mode.width) × \(mode.height)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Marks the best choice for a display.
private struct BestStar: View {
    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 9))
            .foregroundStyle(.yellow)
            .shadow(color: .black.opacity(0.4), radius: 1)
            .accessibilityLabel("Best")
    }
}

private struct RateButton: View {
    let hertz: Int
    let isSelected: Bool
    let isBest: Bool
    /// Added to the tooltip.
    let note: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: "\(hertz)")
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .frame(width: 36, height: 22)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? Color.accentColor : Color.primary.opacity(0.1), in: Capsule())
                .overlay(alignment: .topTrailing) { if isBest { BestStar().offset(x: 2, y: -3) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: "\(hertz) Hz\(note)"))
        .accessibilityLabel(Text(verbatim: "\(hertz) Hz\(note)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Shows the monitor, stand and all, the way it has to be turned.
private struct RotationButton: View {
    let degrees: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "display")
                    .font(.system(size: 13, weight: .medium))
                    // Rotation is counted clockwise, as the monitor is turned.
                    .rotationEffect(.degrees(Double(degrees)))
                    .frame(width: 30, height: 30)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .background(isSelected ? Color.accentColor : Color.primary.opacity(0.1), in: Circle())
                Text(verbatim: "\(degrees)°")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(width: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var name: LocalizedStringKey {
        switch degrees {
        case 90: "Turned right (90°)"
        case 180: "Upside down (180°)"
        case 270: "Turned left (270°)"
        default: "Standard"
        }
    }
}

/// Every undistorted size on one slider; applied on letting go.
private struct ResolutionRow: View {
    @Environment(DisplayStore.self) private var store
    let item: DisplayItem
    @State private var draft: Int?

    private var currentIndex: Int {
        guard let current = item.current else { return 0 }
        return item.modes.firstIndex { $0.hasSameSize(as: current) }
            ?? item.modes.indices.min { abs(item.modes[$0].width - current.width) < abs(item.modes[$1].width - current.width) }
            ?? 0
    }

    var body: some View {
        let mode = item.modes[min(draft ?? currentIndex, item.modes.count - 1)]
        SliderRow("Resolution", value: "\(mode.width) × \(mode.height)",
                  low: "textformat.size.larger", high: "textformat.size.smaller") {
            GlidingSlider(
                value: Double(currentIndex), range: 0...Double(item.modes.count - 1), wholeNumbers: true,
                onChange: { draft = Int($0) },
                onCommit: { index in
                    draft = nil
                    withAnimation(.snappy) { store.setSize(item.modes[Int(index)], on: item) }
                }
            )
            .accessibilityLabel("Resolution")
        }
    }
}

private struct BrightnessRow: View {
    @Environment(DisplayStore.self) private var store
    let item: DisplayItem

    var body: some View {
        SliderRow("Brightness", value: "\(Int((item.brightness * 100).rounded()))%",
                  low: "sun.min.fill", high: "sun.max.fill") {
            GlidingSlider(
                value: item.brightness, range: (item.isSoftwareDimmed ? 0.1 : 0)...1,
                onChange: { store.setBrightness($0, on: item) }
            )
            .accessibilityLabel("Brightness")
        }
        .help(item.isSoftwareDimmed ? "Dims the picture; this monitor's backlight can't be controlled." : "")
    }
}

/// A title and value over a slider between two symbols.
private struct SliderRow<Content: View>: View {
    let title: LocalizedStringKey
    let value: String
    let low: String
    let high: String
    @ViewBuilder let slider: Content

    init(_ title: LocalizedStringKey, value: String, low: String, high: String, @ViewBuilder slider: () -> Content) {
        self.title = title
        self.value = value
        self.low = low
        self.high = high
        self.slider = slider()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionTitle(title)
                Spacer()
                Text(verbatim: value).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Image(systemName: low).foregroundStyle(.secondary).frame(width: 20)
                slider.controlSize(.small)
                Image(systemName: high).foregroundStyle(.secondary).frame(width: 20)
            }
            // Some symbols show a letter of the system's language.
            .environment(\.locale, Locale(identifier: "en"))
        }
    }
}
