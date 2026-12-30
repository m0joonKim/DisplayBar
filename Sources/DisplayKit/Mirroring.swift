import CoreGraphics

/// Which display shows another's picture. Only the arithmetic; nothing here
/// changes a display.
public struct Mirroring<ID: Hashable>: Equatable {
    /// By the display that mirrors, the one it shows.
    public private(set) var sources: [ID: ID]

    public init(_ sources: [ID: ID] = [:]) { self.sources = sources }

    /// Has a display show another's picture, or its own again. macOS doesn't
    /// chain mirrors: those that showed this display's picture go with it, and
    /// one that shows a third display's picture stands for that one.
    public mutating func set(_ id: ID, to source: ID?) {
        guard let source else {
            sources[id] = nil
            return
        }
        let origin = sources[source] ?? source
        guard origin != id else { return }
        for (follower, shown) in sources where shown == id { sources[follower] = origin }
        sources[id] = origin
    }
}
