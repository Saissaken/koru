import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabListTests {
    let t0 = Date(timeIntervalSince1970: 0)

    @Test func openAppendsAndSelects() {
        var list = TabList()
        let a = list.open(Tab(), at: t0)
        let b = list.open(Tab(), at: t0.addingTimeInterval(1))
        #expect(list.tabs.map(\.id) == [a, b])
        #expect(list.selectedID == b)
    }

    @Test func openAfterAnchorInsertsNextToIt() {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        let c = list.open(Tab(), after: a, selecting: false)
        #expect(list.tabs.map(\.id) == [a, c, b])
        #expect(list.selectedID == b)
    }

    @Test func agentTabsAreNeverSelected() {
        // A window with nothing on screen: a person's first tab shows, an agent's doesn't.
        var list = TabList()
        let agent = list.openForAgent(Tab())
        #expect(list.selectedID == nil)
        let user = list.open(Tab(), selecting: false)
        #expect(list.selectedID == user)
        let second = list.openForAgent(Tab(), after: agent)
        #expect(list.tabs.map(\.id) == [agent, second, user])
        #expect(list.selectedID == user)
    }

    @Test func relaunchNeverSelectsAnAgentTab() throws {
        // Saved with nothing selected: the person's first tab shows, not the agent's before it.
        var list = TabList()
        let agent = list.openForAgent(Tab())
        let popup = list.open(Tab(), openedBy: agent, selecting: false)
        #expect(list.tab(popup)?.isAgents == true)
        #expect(list.selectedID == nil)
        var saved = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
        saved["windows"] = [["window": 0]]
        let onlyAgents = try JSONDecoder().decode(TabList.self, from: JSONSerialization.data(withJSONObject: saved))
        let allAgents = onlyAgents.tabs.allSatisfy(\.isAgents)
        #expect(allAgents)
        #expect(onlyAgents.selectedID == nil)

        let user = list.open(Tab(), selecting: false)
        saved = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
        saved["windows"] = [["window": 0], ["window": 1, "selectedID": agent.uuidString]] as [[String: Any]]
        let mixed = try JSONDecoder().decode(TabList.self, from: JSONSerialization.data(withJSONObject: saved))
        #expect(mixed.selectedID == user)
        // A selection the person saved stays, even an agent's tab they were looking at.
        #expect(mixed.seen(fromWindow: 1).selectedID == agent)
    }

    @Test func personsTabsAreSavedWithoutAnAgentMark() throws {
        let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(Tab())) as? [String: Any])
        #expect(object["openedByAgent"] == nil)
    }

    @Test func closingSelectedPicksMostRecentlyUsed() {
        var list = TabList()
        let a = list.open(Tab(), at: t0)
        let b = list.open(Tab(), at: t0.addingTimeInterval(1))
        let c = list.open(Tab(), at: t0.addingTimeInterval(2))
        list.select(a, at: t0.addingTimeInterval(3))
        list.select(c, at: t0.addingTimeInterval(4))
        list.close(c)
        #expect(list.selectedID == a)
        list.close(a)
        #expect(list.selectedID == b)
        list.close(b)
        #expect(list.selectedID == nil)
        #expect(list.isEmpty)
    }

    @Test func closingUnselectedKeepsSelection() {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        list.close(a)
        #expect(list.selectedID == b)
    }

    @Test func selectAdjacentWraps() {
        var list = TabList()
        let a = list.open(Tab())
        _ = list.open(Tab())
        let c = list.open(Tab())
        list.selectAdjacent(offset: 1)
        #expect(list.selectedID == a)
        list.selectAdjacent(offset: -1)
        #expect(list.selectedID == c)
    }

    @Test func selectPositionNineMeansLast() {
        var list = TabList()
        let a = list.open(Tab())
        _ = list.open(Tab())
        let c = list.open(Tab())
        list.select(position: 0)
        #expect(list.selectedID == a)
        list.select(position: 8)
        #expect(list.selectedID == c)
        list.select(position: 5)
        #expect(list.selectedID == c)
    }

    @Test func moveClampsDestination() {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        list.move(a, to: 99)
        #expect(list.tabs.map(\.id) == [b, a])
        list.move(a, to: -3)
        #expect(list.tabs.map(\.id) == [a, b])
    }

    @Test func decodingFixesMissingSelection() throws {
        let tab = Tab(url: URL(string: "https://example.com"))
        var object = try versionOneObject(TabList(tabs: [tab]))
        object["selectedID"] = UUID().uuidString
        let broken = try JSONSerialization.data(withJSONObject: object)
        let list = try JSONDecoder().decode(TabList.self, from: broken)
        #expect(list.selectedID == tab.id)
    }

    @Test func displayTitleFallsBackToHost() {
        #expect(Tab(url: URL(string: "https://news.ycombinator.com/item"), title: "  ").displayTitle == "news.ycombinator.com")
        #expect(Tab(title: "Hello").displayTitle == "Hello")
        #expect(Tab().displayTitle.isEmpty)
    }
}
