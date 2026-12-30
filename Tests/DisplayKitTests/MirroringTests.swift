import Testing
@testable import DisplayKit

@Suite struct MirroringTests {
    @Test func changesOnlyTheDisplayAskedFor() {
        var mirroring = Mirroring<String>()
        mirroring.set("LG", to: "Mac")
        #expect(mirroring.sources == ["LG": "Mac"])
        mirroring.set("Samsung", to: "Mac")
        mirroring.set("LG", to: nil)
        #expect(mirroring.sources == ["Samsung": "Mac"])
    }

    @Test func switchesSource() {
        var mirroring = Mirroring(["LG": "Mac"])
        mirroring.set("LG", to: "Samsung")
        #expect(mirroring.sources == ["LG": "Samsung"])
    }

    @Test func neverChains() {
        // Those showing the Mac go with it.
        var mirroring = Mirroring(["LG": "Mac"])
        mirroring.set("Mac", to: "Samsung")
        #expect(mirroring.sources == ["LG": "Samsung", "Mac": "Samsung"])
        // The LG shows the Mac, so the Samsung does too.
        mirroring = Mirroring(["LG": "Mac"])
        mirroring.set("Samsung", to: "LG")
        #expect(mirroring.sources == ["LG": "Mac", "Samsung": "Mac"])
    }

    @Test func neverMirrorsItself() {
        var mirroring = Mirroring(["LG": "Mac"])
        mirroring.set("Mac", to: "LG")
        #expect(mirroring.sources == ["LG": "Mac"])
        mirroring.set("Mac", to: "Mac")
        #expect(mirroring.sources == ["LG": "Mac"])
    }
}
