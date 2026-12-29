import CoreGraphics
import Foundation

/// How the displays relate to each other: which is the main one, mirroring
/// and rotation.
public enum Arrangement {
    public static var isMirrored: Bool { Display.onlineIDs.contains { CGDisplayIsInMirrorSet($0) != 0 } }

    /// Shows the main display's picture on all the others, or stops doing so.
    public static func setMirrored(_ isOn: Bool) throws {
        guard isOn != isMirrored else { return }
        let ids = Display.onlineIDs, main = CGMainDisplayID()
        if isOn { saveOrigins(of: ids) }
        try configure { config in
            for id in ids where id != main {
                let result = CGConfigureDisplayMirrorOfDisplay(config, id, isOn ? main : kCGNullDirectDisplay)
                guard result == .success else { return result }
            }
            return .success
        }
        // Puts the displays back where they were beside each other.
        if !isOn { try restoreOrigins(of: ids) }
    }

    /// The main display is the one at (0, 0); the rest keep their places around it.
    public static func setMain(_ id: CGDirectDisplayID) throws {
        guard CGDisplayIsMain(id) == 0 else { return }
        guard !isMirrored else { throw DisplayError("Turn off mirroring first.") }
        let offset = CGDisplayBounds(id).origin
        try setOrigins(Display.onlineIDs.map { id in
            let origin = CGDisplayBounds(id).origin
            return (id, CGPoint(x: origin.x - offset.x, y: origin.y - offset.y))
        })
    }

    /// Moves displays, keeping the main one main: whatever origin it's given
    /// becomes (0, 0), and the rest move with it.
    public static func place(_ frames: [CGDirectDisplayID: CGRect]) throws {
        guard !isMirrored else { throw DisplayError("Turn off mirroring first.") }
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

    private static func saveOrigins(of ids: [CGDirectDisplayID]) {
        var origins: [String: [Int]] = [:]
        for id in ids {
            let origin = CGDisplayBounds(id).origin
            origins[Display.storageKey(of: id)] = [Int(origin.x), Int(origin.y)]
        }
        UserDefaults.standard.set(origins, forKey: originsKey)
    }

    private static func restoreOrigins(of ids: [CGDirectDisplayID]) throws {
        guard let origins = UserDefaults.standard.dictionary(forKey: originsKey) as? [String: [Int]] else { return }
        UserDefaults.standard.removeObject(forKey: originsKey)
        let places = ids.compactMap { id in origins[Display.storageKey(of: id)].map { (id, $0) } }
        // Two identical monitors share a key and can't be told apart.
        guard places.count == ids.count, origins.count == ids.count else { return }
        try setOrigins(places.map { ($0, CGPoint(x: $1[0], y: $1[1])) })
    }
}
