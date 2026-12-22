#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Commands from the command bar and MCP, and the keys that run them.
extension SmokeTest {
    /// The same commands agents use over MCP, and the command bar running them.
    static func checkCommands(model: BrowserModel) async throws {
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
        try await checkSettings(model: model)
        let orphans = model.commandsWithoutRunner
        try expect(orphans.isEmpty, "every command has a runner (missing: \(orphans.map(\.rawValue).joined(separator: ", ")))")
        let all = try await model.run(CommandInvocation(.commandsList)).text
        try expect(model.commands.descriptors.allSatisfy { all.contains("\"\($0.id.rawValue)\"") }, "commands.list lists every command")
    }

    /// Keys run commands; changing them over MCP updates the menus, and a reset brings the defaults back.
    static func checkShortcuts(model: BrowserModel) async throws {
        func chord(_ text: String) -> KeyChord { KeyChord(parsing: text)! }
        func menuItem(_ invocation: CommandInvocation, in menu: NSMenu? = NSApp.mainMenu) -> NSMenuItem? {
            for item in menu?.items ?? [] {
                if item.representedObject as? CommandInvocation == invocation { return item }
                if let found = menuItem(invocation, in: item.submenu) { return found }
            }
            return nil
        }
        try expect(model.shortcuts.invocation(for: chord("cmd+t")) == CommandInvocation(.tabsNew), "⌘T runs New Tab")
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent == "r", "the menu shows ⌘R for Reload Page")
        try await model.run(CommandInvocation(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+shift+k")]))
        try expect(model.shortcuts.invocation(for: chord("shift+cmd+k")) == CommandInvocation(.tabsCopyLink), "shortcuts.set adds a key")
        do {
            try await model.run(CommandInvocation(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+t")]))
            try expect(false, "a key another command uses fails without takeOver")
        } catch is CommandError {}
        try await model.run(CommandInvocation(.shortcutsRemove, ["command": .string("page.reload")]))
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent.isEmpty == true, "the menu drops a removed key")
        let list = try await model.run(CommandInvocation(.shortcutsList))
        try expect(list.text.contains("tabs.copyLink") && list.text.contains("shift+cmd+k"), "shortcuts.list shows the new key")
        try await model.run(CommandInvocation(.shortcutsReset))
        try expect(model.shortcuts.changed.isEmpty, "shortcuts.reset brings every default back")
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent == "r", "and the menu shows ⌘R again")
        try await checkTabKeys(model: model)
    }

    /// ⌘1 goes to the first tab in the sidebar; ⌃Tab, tapped, goes back to the tab before and again returns.
    private static func checkTabKeys(model: BrowserModel) async throws {
        guard let original = model.tabs.selectedID, let first = model.session.listedTabs.first?.id,
              let invocation = model.shortcuts.invocation(for: KeyChord(parsing: "cmd+1")!)
        else { return try expect(false, "⌘1 runs a command and the sidebar lists a tab") }
        try await model.run(invocation)
        try expect(model.tabs.selectedID == first, "⌘1 switches to the first tab in the sidebar")
        if model.tabs.tabs.count >= 2 {
            let recent = CommandInvocation(.tabsRecentNext)
            try await model.run(recent)
            try expect(model.tabs.selectedID != first, "⌃Tab switches to the tab used before")
            try await model.run(recent)
            try expect(model.tabs.selectedID == first, "⌃Tab again comes back")
        }
        model.select(original)
    }
}
#endif
