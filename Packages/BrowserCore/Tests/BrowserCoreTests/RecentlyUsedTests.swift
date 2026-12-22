import Testing
@testable import BrowserCore

@Suite struct RecentlyUsedTests {
    @Test func dropsTheLeastRecentlyUsedPastTheLimit() {
        var recent = RecentlyUsed<String>(limit: 2)
        let first = recent.use("a")
        let second = recent.use("b")
        #expect(first.isEmpty)
        #expect(second.isEmpty)
        // Using "a" again makes "b" the oldest.
        let again = recent.use("a")
        #expect(again.isEmpty)
        let dropped = recent.use("c")
        #expect(dropped == ["b"])
        #expect(recent.count == 2)
    }

    @Test func neverDropsTheKeyJustUsed() {
        var recent = RecentlyUsed<Int>(limit: 1)
        _ = recent.use(1)
        let dropped = recent.use(2)
        #expect(dropped == [1])
        let same = recent.use(2)
        #expect(same.isEmpty)
    }

    @Test func removedKeysFreeTheirPlace() {
        var recent = RecentlyUsed<String>(limit: 2)
        _ = recent.use("a")
        _ = recent.use("b")
        recent.remove("a")
        let afterRemove = recent.use("c")
        #expect(afterRemove.isEmpty)
        recent.removeAll()
        #expect(recent.isEmpty)
        #expect(RecentlyUsed<String>(limit: 0).limit == 1)
    }
}
