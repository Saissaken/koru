import Foundation
import Testing
@testable import BrowserCore

@Suite struct DuplicateTabsTests {
    private let base = Date(timeIntervalSince1970: 1_000_000)

    private func tab(_ address: String, usedAt minutes: Double) -> Tab {
        Tab(url: URL(string: address), lastActiveAt: base.addingTimeInterval(minutes * 60))
    }

    @Test func opensTheTabAlreadyShowingThePage() {
        let older = tab("https://news.example/", usedAt: 1)
        let newer = tab("http://www.news.example#top", usedAt: 5)
        let other = tab("https://other.example/", usedAt: 9)
        let list = TabList(tabs: [older, newer, other], selectedID: other.id)
        #expect(list.openTab(showing: URL(string: "https://news.example")!) == newer.id)
        #expect(list.openTab(showing: URL(string: "https://news.example/today")!) == nil)
    }

    @Test func keepsTheSelectedTabOfEachPage() {
        let a1 = tab("https://a.example/", usedAt: 1)
        let a2 = tab("https://a.example", usedAt: 2)
        let a3 = tab("https://www.a.example/", usedAt: 3)
        let b = tab("https://b.example/", usedAt: 4)
        let list = TabList(tabs: [a1, a2, a3, b], selectedID: a1.id)
        #expect(list.duplicateIDs(in: list.tabs) == [a2.id, a3.id])
    }

    @Test func keepsTheMostRecentWhenNoneIsSelected() {
        let a1 = tab("https://a.example/", usedAt: 1)
        let a2 = tab("https://a.example/", usedAt: 7)
        let b = tab("https://b.example/", usedAt: 4)
        let list = TabList(tabs: [a1, a2, b], selectedID: b.id)
        #expect(list.duplicateIDs(in: list.tabs) == [a1.id])
    }

    @Test func neverClosesPinnedOrKeptTabsAndPrefersAPinnedOne() {
        var pinned = tab("https://a.example/", usedAt: 1)
        pinned.pinnedURL = pinned.url
        let a2 = tab("https://a.example/", usedAt: 7)
        let agent = tab("https://a.example/", usedAt: 8)
        let blank1 = Tab()
        let blank2 = Tab()
        let other = tab("https://b.example/", usedAt: 9)
        let list = TabList(tabs: [pinned, a2, agent, blank1, blank2, other], selectedID: other.id)
        #expect(list.duplicateIDs(in: list.tabs, keeping: [agent.id]) == [a2.id])
    }

    @Test func tabsInAnotherContainerOrOnAnotherRouteAreNotTheSamePage() {
        let plain = tab("https://mail.example/", usedAt: 1)
        var container = tab("https://mail.example/", usedAt: 2)
        container.containerID = UUID()
        let inbox = tab("https://app.example/#/inbox", usedAt: 3)
        let settings = tab("https://app.example/#/settings", usedAt: 4)
        let list = TabList(tabs: [plain, container, inbox, settings], selectedID: settings.id)
        #expect(list.duplicateIDs(in: list.tabs).isEmpty)
        #expect(list.openTab(showing: URL(string: "https://mail.example")!) == plain.id)
        #expect(list.openTab(showing: URL(string: "https://mail.example")!, excluding: [plain.id]) == nil)
        #expect(list.openTab(showing: URL(string: "https://app.example/#/reports")!) == nil)
        #expect(list.openTab(showing: URL(string: "https://app.example/#/inbox")!) == inbox.id)
    }
}
