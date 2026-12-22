#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Tabs: history, Split View, favorites, sleeping tabs and reordering.
extension SmokeTest {
    /// Visited pages: found by ⌘T once their tab is closed, searchable by agents, cleared by you.
    static func checkHistory(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]))
        try await waitUntil("example.org loads") { model.tabs.selected?.url?.host == "example.org" && model.tabs.selected?.displayTitle == "Example Domain" }
        model.closeSelected()
        let found = try await model.run(CommandInvocation(.historySearch, ["query": .string("example")])).text
        try expect(found.contains("https://example.com/") && found.contains("https://example.org/"), "history.search finds visited pages")
        let closed = model.suggestions(for: "example").map(\.id)
        // Just closed, it may come as the closed tab to reopen instead of a history entry: either offers it.
        let offered = closed.contains("history:https://example.org/") || closed.contains { $0.hasPrefix("closed:") }
        try expect(offered, "⌘T offers a visited page that isn't open (\(closed.prefix(6)))")
        try expect(!closed.contains("history:https://example.com/"), "⌘T doesn't offer history for an open tab")
        try await model.run(CommandInvocation(.historyClear))
        let empty = try await model.run(CommandInvocation(.historySearch)).text
        try expect(!empty.contains("example"), "history.clear forgets every page")
    }

    /// Tabs side by side: opened from ⌘T, swapped, focused, resized, kept awake and closed.
    static func checkSplit(model: BrowserModel) async throws {
        guard model.tabs.tabs.count >= 2, let first = model.tabs.selectedID else { return try expect(false, "two tabs are open for the split") }
        let count = model.tabs.tabs.count
        try perform(model, "split view", expecting: "command")
        try await waitUntil("⌘T runs Split View") { model.tabs.visibleSplit != nil }
        guard let split = model.tabs.visibleSplit else { return }
        try expect(split.leading == first && model.tabs.visibleIDs.count == 2, "the current tab goes left, the tab used last goes right")

        try await model.run(CommandInvocation(.splitSwap))
        try expect(model.tabs.visibleSplit?.leading == split.trailing && model.tabs.selectedID == first, "split.swap swaps the sides")
        try await model.run(CommandInvocation(.splitFocusOther))
        try expect(model.tabs.selectedID == split.trailing && model.tabs.visibleSplit != nil, "split.focusOther focuses the other side")

        let before = model.tabs.visibleSplit?.widths ?? []
        try await model.run(CommandInvocation(.splitResize, ["by": .integer(10)]))
        try expect(model.tabs.visibleSplit?.widths != before, "split.resize moves the divider from the keyboard")
        try await model.run(CommandInvocation(.splitResize))
        try expect(model.tabs.visibleSplit?.widths == [0.5, 0.5], "split.resize without a place evens the tabs out")

        for id in model.tabs.visibleIDs { _ = model.page(for: id) }
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(model.awakePageCount >= model.tabs.visibleIDs.count, "every tab of a split stays awake")

        do {
            try await model.run(CommandInvocation(.splitClose), from: .agent("Smoke"))
            try expect(false, "agents can't change the split")
        } catch is CommandError {
            try expect(true, "agents can't change the split")
        }
        try await model.run(CommandInvocation(.splitClose))
        try expect(model.tabs.split == nil && model.tabs.tabs.count == count, "split.close goes back to one tab and keeps both")
    }

    static func checkFavoritesAndSleep(model: BrowserModel) async throws {
        guard let example = model.tabs.tabs.first(where: { $0.displayTitle == "Example Domain" }) else {
            return try expect(false, "example tab is open")
        }
        model.session.addFavorite(example.id)
        try expect(model.session.library.favorites.count == 1 && model.isFavorite(example.id), "a tab can be added to favorites")
        model.session.editTabs { $0.selectAdjacent(offset: 1) }
        if model.tabs.selectedID == example.id { model.session.editTabs { $0.selectAdjacent(offset: 1) } }
        model.openFavorite(model.session.library.favorites[0])
        try expect(model.tabs.selectedID == example.id && model.tabs.tabs.count == 2, "a favorite goes to its open tab instead of opening another")

        // Wake every tab first, so there is something to put to sleep.
        for tab in model.tabs.tabs { _ = model.page(for: tab.id) }
        // The example tab keeps a sign-in in sessionStorage; the other one gets typed text later.
        guard let other = model.tabs.tabs.first(where: { $0.id != example.id })?.id else { return try expect(false, "a second tab") }
        model.select(other)
        let examplePage = model.page(for: example.id)
        try await waitUntil("the example page is ready") { !examplePage.state.isLoading }
        _ = await examplePage.pageValue("sessionStorage.setItem('koru.signin', 'kept'); return true")
        let awake = model.awakePageCount
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        let after = model.awakePageCount
        try expect(after < awake && after >= 1, "idle tabs go to sleep, the visible one stays awake (\(awake) → \(after))")
        try expect(!model.session.isAwake(example.id), "the example tab sleeps")
        model.select(example.id)
        try await waitUntil("a sleeping tab wakes up when opened") { model.state(of: example.id)?.isLoading == false && model.state(of: example.id)?.url != nil }
        let kept = await model.page(for: example.id).pageValue("return sessionStorage.getItem('koru.signin')")
        try expect(kept == "kept", "a woken tab keeps the sign-in it held in sessionStorage (\(kept ?? "nil"))")

        // Typed, unsent text keeps a tab awake.
        let otherPage = model.page(for: other)
        try await waitUntil("the other tab is ready") { !otherPage.state.isLoading }
        _ = await otherPage.pageValue("const f = document.createElement('textarea'); document.body.appendChild(f); f.value = 'draft'; return true")
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(model.session.isAwake(other), "a tab with typed, unsent text stays awake")
        model.select(other)

        model.toggleFavoriteForSelectedTab()
        model.select(example.id)
        model.toggleFavoriteForSelectedTab()
        try expect(!model.session.library.favorites.contains { $0.matches(example.url) }, "⌘D removes a favorite")
    }

    static func checkReorder(model: BrowserModel) async throws {
        let startProfile = model.activeProfile.id
        model.switchProfile(position: 0)
        guard model.tabs.tabs.count >= 2, let example = model.tabs.tabs.first(where: { $0.displayTitle == "Example Domain" }) else {
            return try expect(false, "two tabs are open to reorder")
        }
        func run(_ id: CommandID, _ arguments: [String: CommandValue]) async throws -> String {
            try await model.run(CommandInvocation(id, arguments)).text
        }

        // Start with every tab in the list: earlier checks can leave a favorite holding one.
        for favorite in model.session.library.favorites { model.session.removeFavorite(favorite.id) }

        // Tabs
        let order = model.tabs.tabs.map(\.id)
        let last = order.count - 1
        let moved = try await run(.tabsMove, ["id": .string(order[0].uuidString), "index": .integer(last)])
        try expect(model.tabs.tabs.last?.id == order[0] && moved.contains(order[0].uuidString), "tabs.move moves a tab")
        do {
            _ = try await run(.tabsMove, ["id": .string(order[0].uuidString), "index": .integer(99)])
            try expect(false, "tabs.move refuses a position past the end")
        } catch is CommandError {
            try expect(true, "tabs.move refuses a position past the end")
        }
        model.moveListedTab(order[0], to: 0)
        try expect(model.tabs.tabs.first?.id == order[0], "dragging a tab to the top moves it there")

        // Favorites hold their own tab, so it shows once.
        let count = model.tabs.tabs.count
        model.session.addFavorite(example.id)
        try expect(model.session.library.favorite(owning: example.id) != nil && !model.session.listedTabs.contains { $0.id == example.id },
                   "a favorite holds its tab, outside the tab list")
        guard let other = model.tabs.tabs.first(where: { $0.id != example.id }) else { return try expect(false, "a second tab") }
        model.select(other.id)
        model.openFavorite(model.session.library.favorites[0])
        model.openFavorite(model.session.library.favorites[0])
        try expect(model.tabs.selectedID == example.id && model.tabs.tabs.count == count, "clicking a favorite twice goes to its one tab")
        model.session.addFavorite(other.id)
        try expect(model.session.library.favorites.count == 2 && model.session.listedTabs.count == count - 2, "both tabs live in favorites")
        let second = model.session.library.favorites[1].id
        _ = try await run(.favoritesMove, ["id": .string(second.uuidString), "index": .integer(0)])
        try expect(model.session.library.favorites.first?.id == second, "favorites.move reorders favorites")
        for favorite in model.session.library.favorites { model.session.removeFavorite(favorite.id) }
        try expect(model.session.listedTabs.count == count, "removing favorites puts their tabs back in the list")

        try await checkProfileEdits(model: model, startProfile: startProfile)
    }
}
#endif
