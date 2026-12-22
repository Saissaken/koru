import Foundation
import Testing
@testable import BrowserCore

@Suite struct ConfirmationTests {
    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-03-10 15:30 UTC.
    private static let now = Date(timeIntervalSince1970: 1_773_156_600)

    @Test func historyRangesStartWhereTheirNameSays() throws {
        let calendar = Self.utc
        #expect(HistoryClearRange.lastHour.start(now: Self.now, calendar: calendar) == Self.now.addingTimeInterval(-3600))
        let midnight = calendar.startOfDay(for: Self.now)
        #expect(HistoryClearRange.today.start(now: Self.now, calendar: calendar) == midnight)
        #expect(HistoryClearRange.todayAndYesterday.start(now: Self.now, calendar: calendar) == midnight.addingTimeInterval(-86_400))
        #expect(HistoryClearRange.all.start(now: Self.now, calendar: calendar) == nil)
    }

    @Test func historyRangeArgumentDefaultsToAll() {
        #expect(HistoryClearRange(argument: nil) == .all)
        #expect(HistoryClearRange(argument: "lasthour") == .lastHour)
        #expect(HistoryClearRange(argument: " todayAndYesterday ") == .todayAndYesterday)
        #expect(HistoryClearRange(argument: "week") == nil)
    }

    @Test func clearingPartOfHistoryKeepsOlderPages() throws {
        var history = BrowsingHistory()
        let old = try #require(URL(string: "https://old.example/"))
        let recent = try #require(URL(string: "https://recent.example/"))
        history.record(old, title: "Old", at: Self.now.addingTimeInterval(-7200))
        history.record(recent, title: "Recent", at: Self.now.addingTimeInterval(-60))
        let removed = history.removeVisits(since: Self.now.addingTimeInterval(-3600))
        #expect(removed.map(\.url) == [recent])
        #expect(history.entries.map(\.url) == [old])
        #expect(history.removeVisits(since: Self.now).isEmpty)
    }

    @Test func clearingPartOfHistoryForgetsThoseSitesSearches() throws {
        var searches = SiteSearches()
        for (page, action) in [("https://www.amazon.com/", "https://www.amazon.com/s"), ("https://www.ebay.com/", "https://www.ebay.com/sch")] {
            let form = SearchFormSubmission(page: try #require(URL(string: page)), action: try #require(URL(string: action)),
                                            fields: [(name: "k", value: "lamp")], searchField: "k")
            searches.learn(form)
        }
        searches.forgetSites(of: [try #require(URL(string: "https://amazon.com/dp/123"))])
        #expect(searches.shortcuts.map(\.keyword) == ["ebay"])
    }

    @Test func onlyIrreversibleCommandsAsk() {
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.historyClear)))
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.agentsDisconnect)))
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.agentsRevoke, ["client": .string("Codex")])))
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.agentsRemoteStop)))
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.privacyClearWebsiteData)))
        #expect(!CommandConfirmation.asksFirst(CommandInvocation(.privacyClearWebsiteData, ["site": .string("example.com")])))
        #expect(CommandConfirmation.asksFirst(CommandInvocation(.profilesDelete, ["profile": .string("Work")])))
        #expect(!CommandConfirmation.asksFirst(CommandInvocation(.profilesRename, ["name": .string("Work")])))
        // Closing tabs has Undo instead.
        #expect(!CommandConfirmation.asksFirst(CommandInvocation(.tabsClose)))
    }

    @Test func onlyThePersonRenamesOrDeletesProfiles() throws {
        let catalog = CommandCatalog()
        let delete = try #require(catalog.descriptor(.profilesDelete))
        let rename = try #require(catalog.descriptor(.profilesRename))
        #expect(!delete.availableToAgents && delete.isDestructive)
        #expect(!rename.availableToAgents)
        // ⌘T lists one Delete entry per profile.
        #expect(delete.choiceArgument?.name == "profile")
        #expect(rename.choiceArgument == nil)
        #expect(!MCPServer(catalog: catalog).tools.contains { $0.id == .profilesDelete })
        // The icon too: ⌘T lists the icons, agents don't see it.
        let setSymbol = try #require(catalog.descriptor(.profilesSetSymbol))
        #expect(!setSymbol.availableToAgents && !setSymbol.isDestructive)
        #expect(setSymbol.choiceArgument?.name == "symbol")
        #expect(!MCPServer(catalog: catalog).tools.contains { $0.id == .profilesSetSymbol })
    }

    @Test func agentsAreFoundByNameOrID() throws {
        var access = AgentAccess()
        let code = access.add(name: "Claude Code")
        access.add(name: "Codex")
        #expect(access.client(matching: "claude code")?.id == code.id)
        #expect(access.client(matching: code.id.uuidString)?.name == "Claude Code")
        #expect(access.client(matching: "Cursor") == nil)
    }

    @Test func aFullFavoritesGridSaysSo() throws {
        var library = ProfileLibrary()
        for index in 0..<ProfileLibrary.maxFavorites {
            library.addFavorite(url: try #require(URL(string: "https://site\(index).example/")), title: "\(index)")
        }
        #expect(library.isFavoritesFull)
        #expect(!library.addFavorite(url: try #require(URL(string: "https://one-more.example/")), title: "More"))
        #expect(ProfileLibrary.favoritesFullMessage.contains("\(ProfileLibrary.maxFavorites)"))
    }
}
