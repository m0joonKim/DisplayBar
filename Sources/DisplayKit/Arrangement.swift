import CoreGraphics
import Foundation

/// How the displays relate to each other: which is the main one, mirroring
/// and rotation.
public enum Arrangement {
    /// The display whose picture this one shows, if not its own.
    public static func mirrorSource(of id: CGDirectDisplayID) -> CGDirectDisplayID? {
        let source = CGDisplayMirrorsDisplay(id)
        return source == kCGNullDirectDisplay ? nil : source
    }

    private static var mirroring: Mirroring<CGDirectDisplayID> {
        Mirroring(Dictionary(uniqueKeysWithValues: Display.onlineIDs.compactMap { id in mirrorSource(of: id).map { (id, $0) } }))
    }

    /// Has one display show another's picture, or its own again.
    public static func setMirror(_ id: CGDirectDisplayID, of source: CGDirectDisplayID?) throws {
        var wanted = mirroring
        wanted.set(id, to: source)
        try apply(wanted)
    }

    /// Shows the main display's picture on all the others, or stops all
    /// mirroring.
    public static func setMirrored(_ isOn: Bool) throws {
        let main = CGMainDisplayID()
        try apply(Mirroring(isOn ? Dictionary(uniqueKeysWithValues: Display.onlineIDs.filter { $0 != main }.map { ($0, main) }) : [:]))
    }

    private static func apply(_ wanted: Mirroring<CGDirectDisplayID>) throws {
        let ids = Display.onlineIDs, before = mirroring
        guard wanted != before else { return }
        saveOrigins(of: ids.filter { before.sources[$0] == nil })
        try configure { config in
            // The main display is about to show another, which takes its place.
            if let next = wanted.sources[CGMainDisplayID()] {
                let offset = CGDisplayBounds(next).origin
                for id in ids where before.sources[id] == nil && wanted.sources[id] == nil {
                    let origin = CGDisplayBounds(id).origin
                    let result = CGConfigureDisplayOrigin(config, id, Int32(origin.x - offset.x), Int32(origin.y - offset.y))
                    guard result == .success else { return result }
                }
            }
            for id in ids where wanted.sources[id] != before.sources[id] {
                let result = CGConfigureDisplayMirrorOfDisplay(config, id, wanted.sources[id] ?? kCGNullDirectDisplay)
                guard result == .success else { return result }
            }
            return .success
        }
        // Puts the displays with their own picture again back where they were.
        try restoreOrigins(of: ids.filter { before.sources[$0] != nil && wanted.sources[$0] == nil })
    }

    /// The main display is the one at (0, 0); the rest keep their places around it.
    public static func setMain(_ id: CGDirectDisplayID) throws {
        guard CGDisplayIsMain(id) == 0 else { return }
        guard mirrorSource(of: id) == nil else { throw DisplayError("Turn off this display's mirroring first.") }
        let offset = CGDisplayBounds(id).origin
        try setOrigins(Display.onlineIDs.filter { mirrorSource(of: $0) == nil }.map { id in
            let origin = CGDisplayBounds(id).origin
            return (id, CGPoint(x: origin.x - offset.x, y: origin.y - offset.y))
        })
    }

    /// Moves displays, keeping the main one main: whatever origin it's given
    /// becomes (0, 0), and the rest move with it.
    public static func place(_ frames: [CGDirectDisplayID: CGRect]) throws {
        guard let main = frames[CGMainDisplayID()]?.origin else { return }
        try setOrigins(frames.map { ($0, CGPoint(x: $1.minX - main.x, y: $1.minY - main.y)) })
    }

    private static func setOrigins(_ origins: [(CGDirectDisplayID, CGPoint)]) throws {
        try configure { config in
            for (id, origin) in origins {
                let result = CGConfigureDisplayOrigin(config, id, Int32(origin.x), Int32(origin.y))
                guard result == .success else { return result }
            }
            return .success
        }
    }

    // MARK: Rotation

    /// macOS has no public API to rotate a display, so this uses the class
    /// System Settings does, from the private MonitorPanel framework.
    @MainActor
    private static func panelDisplay(_ id: CGDirectDisplayID) -> NSObject? {
        let path = "/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel"
        guard dlopen(path, RTLD_LAZY) != nil,
              let manager = (NSClassFromString("MPDisplayMgr") as? NSObject.Type)?.init(),
              manager.responds(to: NSSelectorFromString("displays")),
              let displays = manager.value(forKey: "displays") as? [NSObject] else { return nil }
        let needed = ["displayID", "orientation", "setOrientation:", "canChangeOrientation"]
        return displays.first { display in
            needed.allSatisfy { display.responds(to: NSSelectorFromString($0)) }
                && (display.value(forKey: "displayID") as? NSNumber)?.uint32Value == id
        }
    }

    @MainActor
    public static func canRotate(_ id: CGDirectDisplayID) -> Bool {
        // macOS would turn a laptop's own screen too, which nobody wants.
        CGDisplayIsBuiltin(id) == 0
            && panelDisplay(id)?.value(forKey: "canChangeOrientation") as? Bool ?? false
    }

    /// 0, 90, 180 or 270 degrees.
    @MainActor
    public static func rotate(_ id: CGDirectDisplayID, to degrees: Int) throws {
        // Going back to 0 is always allowed.
        guard [0, 90, 180, 270].contains(degrees), degrees == 0 || canRotate(id),
              let display = panelDisplay(id) else {
            throw DisplayError("This display can't be rotated.")
        }
        display.setValue(degrees, forKey: "orientation")
    }

    // MARK: Helpers

    private static func configure(_ change: (CGDisplayConfigRef) -> CGError) throws {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            throw DisplayError("Couldn't change the display settings.")
        }
        guard change(config) == .success else {
            CGCancelDisplayConfiguration(config)
            throw DisplayError("Couldn't change the arrangement.")
        }
        let result = CGCompleteDisplayConfiguration(config, .permanently)
        guard result == .success else {
            throw DisplayError("Couldn't change the arrangement (\(result.rawValue)).")
        }
    }

    private static let originsKey = "originsBeforeMirroring"

    /// Remembers where displays are, over what was known of them.
    private static func saveOrigins(of ids: [CGDirectDisplayID]) {
        var origins = UserDefaults.standard.dictionary(forKey: originsKey) as? [String: [Int]] ?? [:]
        for id in ids {
            let origin = CGDisplayBounds(id).origin
            origins[Display.storageKey(of: id)] = [Int(origin.x), Int(origin.y)]
        }
        UserDefaults.standard.set(origins, forKey: originsKey)
    }

    private static func restoreOrigins(of ids: [CGDirectDisplayID]) throws {
        let keys = Display.onlineIDs.map(Display.storageKey)
        // Two identical monitors share a key and can't be told apart.
        guard !ids.isEmpty, Set(keys).count == keys.count,
              let origins = UserDefaults.standard.dictionary(forKey: originsKey) as? [String: [Int]],
              // The places are from the main display, which may be another now.
              let main = origins[Display.storageKey(of: CGMainDisplayID())] else { return }
        try setOrigins(ids.compactMap { id in
            origins[Display.storageKey(of: id)].map { (id, CGPoint(x: $0[0] - main[0], y: $0[1] - main[1])) }
        })
    }
}
