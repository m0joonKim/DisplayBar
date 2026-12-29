import CoreGraphics

/// Works out where displays end up when one is dragged. macOS wants them to
/// touch along an edge without overlapping. Nothing here changes a display.
public enum Placement {
    /// The frames after a display is dropped near a point: it lands on the
    /// closest free edge. Displays it was holding together move up to the rest.
    /// Nil when there's no room.
    public static func frames<ID: Hashable>(
        _ frames: [(id: ID, frame: CGRect)], moving id: ID, to origin: CGPoint
    ) -> [ID: CGRect]? {
        guard let moved = frames.first(where: { $0.id == id })?.frame else { return nil }
        var waiting = frames.filter { $0.id != id }
        guard !waiting.isEmpty else { return nil }
        var placed = [waiting.removeFirst()]
        while !waiting.isEmpty {
            if let index = waiting.firstIndex(where: { next in placed.contains { touches($0.frame, next.frame) } }) {
                placed.append(waiting.remove(at: index))
            } else {
                var next = waiting.removeFirst()
                guard let place = landing(of: next.frame, among: placed.map(\.frame)) else { return nil }
                next.frame.origin = place
                placed.append(next)
            }
        }
        let dropped = CGRect(origin: origin, size: moved.size)
        guard let place = landing(of: dropped, among: placed.map(\.frame)) else { return nil }
        placed.append((id, CGRect(origin: place, size: moved.size)))
        return Dictionary(uniqueKeysWithValues: placed.map { ($0.id, $0.frame) })
    }

    /// The closest place where a frame touches another and overlaps none.
    static func landing(of frame: CGRect, among others: [CGRect]) -> CGPoint? {
        let size = frame.size
        let candidates = others.flatMap { other -> [CGPoint] in
            let x = slide(frame.minX, size.width, along: other.minX, other.maxX)
            let y = slide(frame.minY, size.height, along: other.minY, other.maxY)
            return [CGPoint(x: other.minX - size.width, y: y), CGPoint(x: other.maxX, y: y),
                    CGPoint(x: x, y: other.minY - size.height), CGPoint(x: x, y: other.maxY)]
        }
        return candidates
            .filter { place in
                let landed = CGRect(origin: place, size: size).insetBy(dx: 0.5, dy: 0.5)
                return !others.contains { $0.intersects(landed) }
            }
            .min { distance($0, frame.origin) < distance($1, frame.origin) }
    }

    /// Keeps a side long enough to share, and lines up ends and middles that
    /// are nearly level.
    private static func slide(_ start: CGFloat, _ length: CGFloat, along low: CGFloat, _ high: CGFloat) -> CGFloat {
        let levels = [low, high - length, (low + high - length) / 2]
        if let level = levels.min(by: { abs($0 - start) < abs($1 - start) }), abs(level - start) < 80 {
            return level.rounded()
        }
        let shared = min(length, high - low) / 4
        return min(max(start, low - length + shared), high - shared).rounded()
    }

    private static func touches(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = a.insetBy(dx: -0.5, dy: -0.5).intersection(b)
        return !shared.isNull && max(shared.width, shared.height) > 1
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
