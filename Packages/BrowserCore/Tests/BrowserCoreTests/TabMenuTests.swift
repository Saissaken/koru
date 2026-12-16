import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabMenuTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    @Test func closeOthersKeepsOnlyTheTab() {
        #expect(TabMenu.others(than: b, in: [a, b, c, d]) == [a, c, d])
        #expect(TabMenu.others(than: a, in: [a]).isEmpty)
    }

    @Test func closeOthersOfAFavoritesTabClosesTheWholeList() {
        // A favorite's own tab isn't listed: every listed tab is "another" tab.
        #expect(TabMenu.others(than: d, in: [a, b, c]) == [a, b, c])
    }

    @Test func closeBelowTakesTheTabsAfterIt() {
        #expect(TabMenu.below(b, in: [a, b, c, d]) == [c, d])
        #expect(TabMenu.below(d, in: [a, b, c, d]).isEmpty)
        #expect(TabMenu.below(d, in: [a, b, c]).isEmpty)
    }

    @Test func duplicateKeepsThePageTitleAndFolder() throws {
        let date = Date(timeIntervalSince1970: 10)
        let tab = Tab(url: URL(string: "https://example.com/a"), title: "Example", folder: "Work")
        let copy = try #require(TabMenu.duplicate(of: tab, at: date))
        #expect(copy.id != tab.id)
        #expect(copy.url == tab.url)
        #expect(copy.title == "Example")
        #expect(copy.folder == "Work")
        #expect(copy.lastActiveAt == date)
        #expect(copy.openerID == nil)
    }

    @Test func blankTabsHaveNothingToDuplicate() {
        #expect(TabMenu.duplicate(of: Tab()) == nil)
    }
}
