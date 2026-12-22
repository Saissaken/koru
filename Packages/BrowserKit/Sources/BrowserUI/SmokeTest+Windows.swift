#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// More than one window (AR-08): `window.new` opens one on a profile without a window, commands
/// act on the window in front, the window behind keeps its own profile, and a profile shown in
/// another window brings that window to the front instead of showing twice. A tab moves to the
/// other window with `tabs.moveToWindow`.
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

        if model.profiles.profiles.count == 2 {
            let refused = (try? await model.run(CommandInvocation(.windowNew))) == nil
            try expect(refused && model.windows.count == 2, "with every profile in a window, window.new says so")
        }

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
        if let added { await model.deleteProfile(added) }
    }

    private static func controllers() -> [BrowserWindowController] {
        NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? BrowserWindowController }
    }
}
#endif
