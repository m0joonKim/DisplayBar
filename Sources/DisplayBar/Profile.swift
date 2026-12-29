import DisplayKit
import Foundation

/// A named set of resolutions, refresh rates and brightnesses, one per monitor.
struct Profile: Codable, Identifiable {
    struct Settings: Codable {
        var width: Int
        var height: Int
        var hertz: Int
        var brightness: Double?

        func matches(_ mode: DisplayMode) -> Bool {
            mode.width == width && mode.height == height
        }
    }

    var name: String
    /// By `Display.storageKey`.
    var displays: [String: Settings]
    var id: String { name }

    private static let key = "profiles"

    static func saved() -> [Profile] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? []
    }

    static func save(_ profiles: [Profile]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: key)
    }
}
