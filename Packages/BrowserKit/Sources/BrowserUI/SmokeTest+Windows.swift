#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// More than one window (AR-08): `window.new` opens one on a profile without a window, commands
/// act on the window in front, the window behind keeps its own profile, and a profile shown in
/// another window brings that window to the front instead of showing twice. A tab moves to the
/// other window with `tabs.moveToWindow`. With every profile in a window, `window.new` opens a
/// second window on the profile in front, with its own selection. Confetti plays in every window.
extension SmokeTest {
    static func checkWindows(model: BrowserModel) async throws {
        guard let main = model.frontWindow else { return try expect(false, "the main window is in front") }
        let first = model.profiles.activeID
        var added: Profile.ID?
        if model.profiles.profiles.count < 2 {
            try await model.run(CommandInvocation(.profilesNew, ["name": .string("Second Window")]))
            added = model.profiles.activeID
            model.switchProfile(to: first)
        }
        try expect(model.profiles.activeID == first, "the main window shows the first profile")

        try await model.run(CommandInvocation(.windowNew))
        try await waitUntil("window.new opens a second window in front") { model.windows.count == 2 && model.frontWindow !== main }
        guard let second = model.frontWindow else { return try expect(false, "the new window is in front") }
        try expect(model.profiles.activeID != first, "the new window shows another profile")
        try expect(model.content(of: main).profileID == first, "the main window keeps showing its profile")
        try expect(controllers().count == 2, "two browser windows are on screen")

        try await model.run(CommandInvocation(.profilesSwitch, ["profile": .string(first.uuidString)]))
        try await waitUntil("switching to the main window's profile brings that window in front") { model.frontWindow === main }
        try expect(model.profiles.activeID == first, "the main window's profile is active again")
        try expect(model.content(of: second).profileID != first, "the second window still shows its own profile")

        guard let page = URL(string: "about:blank#moved") else { return }
        model.openInNewTab(page)
        // The page may report its address a little differently once loaded: compare with the tab's own.
        guard let moving = model.tabs.selected else { return try expect(false, "the main window has a tab to move") }
        try await model.run(CommandInvocation(.tabsMoveToWindow))
        try await waitUntil("tabs.moveToWindow brings the other window in front") { model.frontWindow === second }
        try expect(model.tabs.selected?.url == moving.url, "the moved tab is selected in the other window")
        try expect(model.content(of: main).tabs.tab(moving.id) == nil, "the tab left the main window")

        controllers().first { $0.windowState === second }?.window?.close()
        try await waitUntil("closing the second window leaves one") { model.windows.count == 1 && controllers().count == 1 }
        try await waitUntil("the main window stays in front") { model.frontWindow === main }
        try await checkSameProfileWindows(model: model, main: main)
        if let added { await model.deleteProfile(added) }
    }

    /// Once every profile has a window, ⌘N opens another on the profile in front. Each window keeps
    /// its own selected tab, and a tab both select shows in the window in front only.
    private static func checkSameProfileWindows(model: BrowserModel, main: WindowState) async throws {
        let profile = model.profiles.activeID
        guard let first = URL(string: "about:blank#main-window"), let second = URL(string: "about:blank#second-window") else { return }
        model.openInNewTab(first)
        guard let mainTab = model.tabs.selectedID else { return try expect(false, "the main window has a tab selected") }
        var opened: [WindowState] = []
        for _ in model.profiles.profiles.indices {
            model.focus(main)
            try await waitUntil("the main window is in front") { model.frontWindow === main }
            let count = model.windows.count
            try await model.run(CommandInvocation(.windowNew))
            try await waitUntil("window.new opens a window") { model.windows.count == count + 1 && model.frontWindow !== main }
            guard let window = model.frontWindow else { break }
            opened.append(window)
            if window.profileID == profile { break }
        }
        guard let twin = opened.last, twin.profileID == profile else {
            return try expect(false, "with every profile in a window, window.new opens another on the profile in front")
        }
        try expect(twin.slot != main.slot, "the two windows have their own numbers on the profile")
        try expect(model.tabs.selectedID != mainTab, "the new window doesn't take the main window's tab")
        if model.commandBar != nil { model.dismissCommandBar() }
        model.openInNewTab(second)
        guard let twinTab = model.tabs.selectedID else { return try expect(false, "the new window has a tab selected") }
        try expect(model.content(of: main).tabs.selectedID == mainTab, "the main window keeps its own selected tab")

        model.focus(main)
        try await waitUntil("the main window comes back in front") { model.frontWindow === main }
        try expect(model.profiles.activeID == profile, "both windows show the same profile")
        try expect(model.tabs.selectedID == mainTab, "commands act on the main window's selection again")
        try expect(model.content(of: twin).tabs.selectedID == twinTab, "the other window keeps its own tab")
        model.select(twinTab)
        try expect(model.content(of: twin).showsSelectedElsewhere, "a tab both windows select shows in the window in front only")
        if ConfettiView.isAllowed {
            let bursts = ConfettiView.bursts
            model.celebrate()
            try await waitUntil("every window plays the confetti") { ConfettiView.bursts == bursts + model.windows.count }
        }

        for window in opened { model.windowActions?.close(window) }
        try await waitUntil("closing the other windows leaves one") { model.windows.count == 1 && controllers().count == 1 }
        try await waitUntil("the main window stays in front") { model.frontWindow === main }
        try expect(model.tabs.windowNumbers == [main.slot], "a closed window's selection goes with it")
        model.close(twinTab, undoable: false)
        model.close(mainTab, undoable: false)
    }

    private static func controllers() -> [BrowserWindowController] {
        NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? BrowserWindowController }
    }
}
#endif
