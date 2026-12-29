import CoreGraphics
import Testing
@testable import DisplayKit

/// Only the arithmetic: no test changes a real display.
@Suite struct PlacementTests {
    let laptop = CGRect(x: 0, y: 0, width: 1500, height: 1000)
    let monitor = CGRect(x: 1500, y: 0, width: 1900, height: 1200)

    @Test func landsOnTheClosestEdgeAndLinesUp() throws {
        let frames = try #require(Placement.frames(
            [("laptop", laptop), ("monitor", monitor)], moving: "monitor", to: CGPoint(x: -1700, y: 30)))
        #expect(frames["monitor"]?.origin == CGPoint(x: -1900, y: 0))
        #expect(frames["laptop"] == laptop)
    }

    @Test func landsAbove() throws {
        let frames = try #require(Placement.frames(
            [("laptop", laptop), ("monitor", monitor)], moving: "monitor", to: CGPoint(x: -100, y: -1100)))
        #expect(frames["monitor"]?.origin == CGPoint(x: -100, y: -1200))
    }

    @Test func staysWhenBarelyMoved() throws {
        let frames = try #require(Placement.frames(
            [("laptop", laptop), ("monitor", monitor)], moving: "monitor", to: CGPoint(x: 1510, y: 5)))
        #expect(frames["monitor"] == monitor)
    }

    @Test func closesTheGapWhenTheMiddleOneLeaves() throws {
        let last = CGRect(x: 3400, y: 0, width: 1900, height: 1200)
        let frames = try #require(Placement.frames(
            [("laptop", laptop), ("middle", monitor), ("last", last)], moving: "middle", to: CGPoint(x: 100, y: 1100)))
        #expect(frames["last"]?.origin == CGPoint(x: 1500, y: 0))
        let all = Array(frames.values)
        for (index, frame) in all.enumerated() {
            for other in all[(index + 1)...] {
                #expect(!frame.insetBy(dx: 0.5, dy: 0.5).intersects(other))
            }
        }
    }

    @Test func aloneHasNowhereToGo() {
        #expect(Placement.frames([("laptop", laptop)], moving: "laptop", to: .zero) == nil)
    }
}
