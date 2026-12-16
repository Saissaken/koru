#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// Launch with `-SmokeTest YES` to drive the real app end to end and exit with 0 or 1.
/// CI uses it so every change is checked in a running browser, not only compiled.
@MainActor
enum SmokeTest {
    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "SmokeTest") }

    static func storageDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SmokeTest-\(UUID().uuidString)", isDirectory: true)
    }

    static func run(model: BrowserModel) {
        Task { @MainActor in
            do {
                try await check(model: model)
                print("SMOKE OK")
                exit(0)
            } catch {
                print("SMOKE FAILED: \(error)")
                exit(1)
            }
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func check(model: BrowserModel) async throws {
        try expect(model.tabs.isEmpty && model.commandBar?.mode == .newTab, "first launch opens the command bar, no blank tab")

        try perform(model, "example.com", expecting: "open")
        try await waitUntil("example.com loads") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.newTab()
        try expect(model.commandBar != nil, "⌘T opens the command bar")
        try perform(model, "swift concurrency", expecting: "search")
        try expect(model.tabs.tabs.count == 2, "a search from ⌘T opens a new tab")
        try await waitUntil("search goes to Google") { model.tabs.selected?.url?.host?.contains("google") == true }

        model.newTab()
        try perform(model, "example", expecting: "tab")
        try expect(model.tabs.selected?.displayTitle == "Example Domain" && model.tabs.tabs.count == 2, "typing a tab's name switches to it")

        model.openCommandBar(.currentTab)
        try expect(model.commandBar?.initialText == "https://example.com/", "⌘L starts from the current address")
        model.dismissCommandBar()

        model.settings.isSidebarVisible = false
        model.settings.sidebarPosition = .trailing
        model.settings.isSidebarVisible = true

        model.closeSelected()
        try expect(model.tabs.selected?.url?.host?.contains("google") == true, "closing returns to the previous tab")
        model.reopenClosedTab()
        try expect(model.tabs.tabs.count == 2, "⌘⇧T reopens the tab")

        try await checkFeatures(model: model)
        try await checkCommands(model: model)
        try await checkFavoritesAndSleep(model: model)
        try await checkProfiles(model: model)
    }

    private static func checkFeatures(model: BrowserModel) async throws {
        guard let dark = model.features.first(where: { $0.id == "dark-pages" }) else { return try expect(false, "dark pages is built in") }
        try await waitUntil("enabled features install their scripts") { model.installedScriptCount > 0 }
        model.setEnabled(dark, false)
        try await waitUntil("turning a feature off removes its scripts") { model.installedScriptCount == 0 }
        model.setEnabled(dark, true)
        try await waitUntil("turning it back on reinstalls them") { model.installedScriptCount > 0 }
    }

    /// The same commands agents use over MCP, and the command bar running them.
    private static func checkCommands(model: BrowserModel) async throws {
        let visible = model.settings.isSidebarVisible
        try perform(model, "toggle sidebar", expecting: "command")
        try await waitUntil("the command bar runs commands") { model.settings.isSidebarVisible != visible }
        try await model.run(CommandInvocation(.sidebarToggle))
        try expect(model.settings.isSidebarVisible == visible, "commands run directly too")

        let suggestions = model.suggestions(for: "dark")
        try expect(suggestions.contains { $0.id.hasPrefix("command:features.toggle") }, "features can be turned off from the command bar")

        let list = try await model.run(CommandInvocation(.tabsList)).text
        try expect(list.contains("https://example.com/") && list.contains("\"isSelected\""), "tabs.list returns the tabs as JSON")

        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]))
        try expect(model.tabs.tabs.count == count + 1, "tabs.open opens a new tab")
        guard let opened = model.tabs.selectedID?.uuidString else { return try expect(false, "a tab is selected") }
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(opened)]))
        try expect(model.tabs.tabs.count == count, "tabs.close closes it by id")

        do {
            try await model.run(CommandInvocation("tabs.fly"))
            try expect(false, "unknown commands fail")
        } catch let error as CommandError {
            try expect(error == .unknownCommand("tabs.fly"), "unknown commands fail")
        }
        let all = try await model.run(CommandInvocation(.commandsList)).text
        try expect(model.commands.descriptors.allSatisfy { all.contains("\"\($0.id.rawValue)\"") }, "commands.list lists every command")
    }

    private static func checkFavoritesAndSleep(model: BrowserModel) async throws {
        guard let example = model.tabs.tabs.first(where: { $0.displayTitle == "Example Domain" }) else {
            return try expect(false, "example tab is open")
        }
        model.addFavorite(example.id)
        try expect(model.favorites.count == 1 && model.isFavorite(example.id), "a tab can be added to favorites")
        model.selectAdjacent(1)
        if model.tabs.selectedID == example.id { model.selectAdjacent(1) }
        model.openFavorite(model.favorites[0])
        try expect(model.tabs.selectedID == example.id && model.tabs.tabs.count == 2, "a favorite goes to its open tab instead of opening another")

        // Wake every tab first, so there is something to put to sleep.
        for tab in model.tabs.tabs { _ = model.page(for: tab.id) }
        let awake = model.awakePageCount
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        let after = model.awakePageCount
        try expect(after < awake && after >= 1, "idle tabs go to sleep, the visible one stays awake (\(awake) → \(after))")
        model.selectAdjacent(1)
        try await waitUntil("a sleeping tab wakes up when opened") { model.state(of: model.tabs.selectedID!)?.isLoading == false && model.state(of: model.tabs.selectedID!)?.url != nil }

        model.toggleFavoriteForSelectedTab()
        model.select(example.id)
        model.toggleFavoriteForSelectedTab()
        try expect(!model.favorites.contains { $0.matches(example.url) }, "⌘D removes a favorite")
    }

    private static func checkProfiles(model: BrowserModel) async throws {
        let personal = model.activeProfile.id
        model.addProfile()
        let work = model.activeProfile.id
        try expect(work != personal && model.tabs.isEmpty && model.commandBar != nil, "a new profile starts empty with the command bar")
        try perform(model, "example.com", expecting: "open")
        try await waitUntil("the new profile loads its own page") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.switchProfile(position: 0)
        try expect(model.activeProfile.id == personal && model.tabs.tabs.count == 2, "⌃1 goes back to the first profile and its tabs")

        guard let backup = model.exportBackup(of: work) else { return try expect(false, "export a profile") }
        let imported = try model.importBackup(backup.encoded())
        try expect(model.activeProfile.id == imported.id && model.tabs.tabs.count == 1, "importing a backup adds a profile with its tabs")

        await model.deleteProfile(imported.id)
        try expect(model.profiles.profile(imported.id) == nil && model.profiles.profiles.count == 2, "deleting a profile removes it")
    }

    /// Types into the command bar and presses Enter on the first suggestion, as a person would.
    private static func perform(_ model: BrowserModel, _ text: String, expecting kind: String) throws {
        guard let first = model.suggestions(for: text).first else { return try expect(false, "suggestions for \(text)") }
        try expect(first.id.hasPrefix(kind + ":"), "\"\(text)\" suggests \(kind) first")
        model.perform(first)
        try expect(model.commandBar == nil, "Enter closes the command bar")
    }

    private static func expect(_ condition: Bool, _ what: String) throws {
        print(condition ? "  ✓ \(what)" : "  ✗ \(what)")
        if !condition { throw Failure(description: what) }
    }

    private static func waitUntil(_ what: String, timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { try expect(false, what) }
            try await Task.sleep(for: .milliseconds(200))
        }
        try expect(true, what)
    }
}
#endif
