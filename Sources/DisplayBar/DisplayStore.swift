import AppKit
import DisplayKit
import Observation

/// One connected display, as the panel shows it.
@MainActor @Observable
final class DisplayItem: Identifiable {
    enum BrightnessControl {
        /// Still being looked up, or not adjustable.
        case none
        /// The Mac's own backlight.
        case builtin
        /// The monitor's own backlight.
        case ddc(DDC, max: Int)
        /// The picture is darkened instead.
        case software
    }

    nonisolated let display: Display
    let modes: [DisplayMode]
    let presets: [DisplayMode]
    let sharpest: DisplayMode?
    /// Every refresh rate the display has at some size, fastest first.
    private(set) var allRates: [Int] = []
    let rotation: Int
    let canRotate: Bool
    fileprivate(set) var isMain: Bool
    /// The display whose picture this one shows, if not its own.
    fileprivate(set) var mirrorSource: CGDirectDisplayID?
    fileprivate(set) var frame: CGRect
    fileprivate(set) var current: DisplayMode? {
        didSet { if current != oldValue { updateRates() } }
    }
    /// The current size at each refresh rate, fastest first.
    private(set) var rates: [DisplayMode] = []
    fileprivate(set) var control = BrightnessControl.none
    fileprivate(set) var brightness = 1.0
    @ObservationIgnored fileprivate var isWriting = false

    nonisolated var id: CGDirectDisplayID { display.id }

    init(_ display: Display) {
        self.display = display
        modes = display.offeredModes
        presets = display.presets(from: modes)
        sharpest = display.sharpest(of: modes)
        current = display.currentMode
        rotation = display.rotation
        canRotate = Arrangement.canRotate(display.id)
        isMain = display.isMain
        mirrorSource = Arrangement.mirrorSource(of: display.id)
        frame = display.frame
        updateRates()
    }

    /// macOS may offer other modes after each change, so they're read again.
    private func updateRates() {
        rates = current.map(display.refreshRates) ?? []
        allRates = Set(display.refreshRates(ofAny: modes) + rates.map(\.hertz)).sorted(by: >)
    }

    var isSoftwareDimmed: Bool { if case .software = control { true } else { false } }
    var hasBrightness: Bool { if case .none = control { false } else { true } }
}

@MainActor @Observable
final class DisplayStore {
    private(set) var items: [DisplayItem] = []
    /// The displays with a picture and a place of their own.
    var placedItems: [DisplayItem] { items.filter { $0.mirrorSource == nil } }
    private(set) var profiles = Profile.saved()
    var lastError: String?
    /// What puts back the last change, while it can still be undone.
    private var undoSteps: [@MainActor () -> Void] = []
    @ObservationIgnored private var undoExpiry: Task<Void, Never>?
    @ObservationIgnored private let dimmer = SoftwareDimmer()
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    func start() {
        reload()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        // Waking up can reset the gamma tables without the screens changing.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    /// Takes in connected, removed and changed displays.
    func reload() {
        let displays = Display.all()
        dimmer.keepOnly(displays.map(\.id))
        let known = items
        let updated = displays.map { display -> DisplayItem in
            if let item = known.first(where: {
                $0.id == display.id && $0.display.storageKey == display.storageKey
                    && $0.display.name == display.name && $0.rotation == display.rotation
            }), !item.modes.isEmpty {
                item.current = display.currentMode
                item.isMain = display.isMain
                item.mirrorSource = Arrangement.mirrorSource(of: display.id)
                item.frame = display.frame
                // A mode change can reset the gamma tables.
                if item.isSoftwareDimmed { dimmer.setLevel(item.brightness, on: item.id) }
                return item
            }
            let item = DisplayItem(display)
            findBrightnessControl(for: item)
            return item
        }
        // What there was to undo may be about a display that's gone.
        if !known.isEmpty, Set(known.map(\.id)) != Set(updated.map(\.id)) { undoSteps = [] }
        // The Mac first, then monitors in the order they were connected.
        let order = known.map(\.id)
        func place(_ item: DisplayItem) -> Int {
            item.display.isBuiltin ? -1 : order.firstIndex(of: item.id) ?? order.count
        }
        items = updated.enumerated()
            .sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }
            .map(\.element)
    }

    // MARK: Resolution

    /// Changes the size, at the refresh rate chosen for the display if the
    /// size has it, or else the fastest.
    func setSize(_ mode: DisplayMode, on item: DisplayItem) {
        guard item.current?.hasSameSize(as: mode) != true else { return }
        let chosen = UserDefaults.standard.integer(forKey: Self.rateKey(item))
        let rates = item.display.refreshRates(for: mode)
        let best = rates.first { $0.hertz == chosen } ?? rates.first { $0.hertz == mode.hertz } ?? mode
        undoable { setMode(best, on: item) }
    }

    /// Changes the refresh rate. The one a size has by default isn't remembered
    /// as a choice.
    func setRate(_ mode: DisplayMode, on item: DisplayItem) {
        let isDefault = item.modes.contains { $0.hasSameSize(as: mode) && $0.hertz == mode.hertz }
        let key = Self.rateKey(item), before = UserDefaults.standard.integer(forKey: key)
        undoable {
            setMode(mode, on: item)
            guard canUndo else { return }
            UserDefaults.standard.set(isDefault ? 0 : mode.hertz, forKey: key)
            undoSteps.append { UserDefaults.standard.set(before, forKey: key) }
        }
    }

    private static func rateKey(_ item: DisplayItem) -> String { "hertz.\(item.display.storageKey)" }

    private func setMode(_ mode: DisplayMode, on item: DisplayItem) {
        guard mode != item.current, mode.hertz != item.current?.hertz || item.current?.hasSameSize(as: mode) != true
        else { return }
        let before = item.current
        guard apply(mode, on: item), let before else { return }
        undoSteps.append { [weak self] in _ = self?.apply(before, on: item) }
    }

    // MARK: Undo

    /// Makes a change that can be undone, as one, for 15 seconds.
    private func undoable(_ change: () -> Void) {
        let earlier = undoSteps
        undoSteps = []
        change()
        guard canUndo else {
            undoSteps = earlier
            return
        }
        undoExpiry?.cancel()
        undoExpiry = Task {
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { undoSteps = [] }
        }
    }

    var canUndo: Bool { !undoSteps.isEmpty }

    func undo() {
        undoExpiry?.cancel()
        let steps = undoSteps
        undoSteps = []
        steps.forEach { $0() }
    }

    private func apply(_ mode: DisplayMode, on item: DisplayItem) -> Bool {
        do {
            try item.display.setMode(mode, permanently: true)
            item.current = item.display.currentMode
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    // MARK: Arrangement

    // These aren't undone, so an earlier change can't be either: Undo would
    // seem to be about them.
    func setMirror(_ item: DisplayItem, of source: CGDirectDisplayID?) {
        guard source != item.mirrorSource else { return }
        if change({ try Arrangement.setMirror(item.id, of: source) }) { undoSteps = [] }
    }

    func makeMain(_ item: DisplayItem) {
        if change({ try Arrangement.setMain(item.id) }) { undoSteps = [] }
    }

    func rotate(_ item: DisplayItem, to degrees: Int) {
        if change({ try Arrangement.rotate(item.id, to: degrees) }) { undoSteps = [] }
    }

    /// Where every display would be if one were dropped at a point.
    func placement(moving item: DisplayItem, to origin: CGPoint) -> [DisplayItem.ID: CGRect]? {
        Placement.frames(placedItems.map { ($0.id, $0.frame) }, moving: item.id, to: origin)
    }

    func move(_ item: DisplayItem, to origin: CGPoint) {
        guard let frames = placement(moving: item, to: origin) else { return }
        let before = Dictionary(uniqueKeysWithValues: placedItems.map { ($0.id, $0.frame) })
        guard frames != before else { return }
        undoable {
            guard change({ try Arrangement.place(frames) }) else { return }
            undoSteps.append { [weak self] in _ = self?.change { try Arrangement.place(before) } }
        }
    }

    /// Returns whether it worked.
    @discardableResult
    private func change(_ body: () throws -> Void) -> Bool {
        defer { reload() }
        do {
            try body()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    // MARK: Profiles

    /// Saves every display's resolution, refresh rate and brightness, over a profile of the
    /// same name if there is one.
    func saveProfile(named name: String) {
        var displays: [String: Profile.Settings] = [:]
        for item in items {
            guard let mode = item.current else { continue }
            displays[item.display.storageKey] = Profile.Settings(
                width: mode.width, height: mode.height, hertz: mode.hertz,
                brightness: item.hasBrightness ? item.brightness : nil
            )
        }
        let profile = Profile(name: name, displays: displays)
        if let index = profiles.firstIndex(where: { $0.name == name }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        Profile.save(profiles)
    }

    func deleteProfile(_ profile: Profile) {
        profiles.removeAll { $0.id == profile.id }
        Profile.save(profiles)
    }

    /// Displays that aren't connected are skipped.
    func apply(_ profile: Profile) { undoable { applyNow(profile) } }

    private func applyNow(_ profile: Profile) {
        for item in items {
            guard let settings = profile.displays[item.display.storageKey] else { continue }
            if let mode = item.modes.first(where: settings.matches) {
                setMode(item.display.refreshRates(for: mode).first { $0.hertz == settings.hertz } ?? mode, on: item)
            } else if item.current.map(settings.matches) != true {
                lastError = "\(item.display.name): \(settings.width)×\(settings.height) isn't available."
            }
            if let brightness = settings.brightness, abs(brightness - item.brightness) > 0.005 {
                let before = item.brightness
                setBrightness(brightness, on: item)
                undoSteps.append { [weak self] in self?.setBrightness(before, on: item) }
            }
        }
    }

    func isInUse(_ profile: Profile) -> Bool {
        let known = items.filter { profile.displays[$0.display.storageKey] != nil }
        return !known.isEmpty && known.allSatisfy { item in
            guard let settings = profile.displays[item.display.storageKey], let mode = item.current else { return false }
            return settings.matches(mode) && settings.hertz == mode.hertz
                && settings.brightness.map { abs($0 - item.brightness) < 0.02 } != false
        }
    }

    // MARK: Brightness

    /// One press of a brightness key: a sixteenth, as macOS steps. Returns the
    /// new brightness, or nil for displays macOS handles itself.
    func stepBrightness(up: Bool, on id: CGDirectDisplayID) -> Double? {
        guard let item = items.first(where: { $0.id == id }), !item.display.isBuiltin, item.hasBrightness
        else { return nil }
        let lowest = item.isSoftwareDimmed ? 0.1 : 0
        let value = min(max(item.brightness + (up ? 1 : -1) / 16, lowest), 1)
        setBrightness(value, on: item)
        return value
    }

    func setBrightness(_ value: Double, on item: DisplayItem) {
        item.brightness = value
        switch item.control {
        case .none: break
        case .builtin:
            if !BuiltinBrightness.write(value, to: item.id) { lastError = "Couldn't change the brightness." }
        case .software:
            dimmer.setLevel(value, on: item.id)
            UserDefaults.standard.set(value, forKey: Self.key(item))
        case .ddc(let ddc, let max):
            guard !item.isWriting else { return }
            item.isWriting = true
            Task {
                // DDC is slow: while dragging, only the latest value is sent.
                var sent: Int?
                while case let wanted = Int((item.brightness * Double(max)).rounded()), wanted != sent {
                    await Task.detached { _ = ddc.write(DDC.brightness, wanted) }.value
                    sent = wanted
                }
                item.isWriting = false
            }
        }
    }

    /// Picks up changes made with the brightness keys or by the light sensor.
    func updateBuiltinBrightness() {
        for item in items {
            guard case .builtin = item.control, let value = BuiltinBrightness.read(item.id),
                  abs(value - item.brightness) > 0.002 else { continue }
            item.brightness = value
        }
    }

    private func findBrightnessControl(for item: DisplayItem) {
        if item.display.isBuiltin {
            guard let value = BuiltinBrightness.read(item.id) else { return }
            item.brightness = value
            item.control = .builtin
            return
        }
        let id = item.id
        Task {
            let found = await Task.detached { () -> (DDC, current: Int, max: Int)? in
                guard let ddc = DDC(display: id), let value = ddc.read(DDC.brightness) else { return nil }
                return (ddc, value.current, value.max)
            }.value
            if let (ddc, current, max) = found {
                item.brightness = Double(current) / Double(max)
                item.control = .ddc(ddc, max: max)
            } else {
                let saved = UserDefaults.standard.object(forKey: Self.key(item)) as? Double
                item.brightness = saved ?? 1
                item.control = .software
                dimmer.setLevel(item.brightness, on: id)
            }
        }
    }

    private static func key(_ item: DisplayItem) -> String { "dimming.\(item.display.storageKey)" }
}
