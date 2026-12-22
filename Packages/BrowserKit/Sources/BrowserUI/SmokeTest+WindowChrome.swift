#if DEBUG
import AppKit
import BrowserCore
import FeatureKit
import Foundation
import WebEngine
import WebKit

/// The window without a title bar, the sidebar peek, and the window and search settings.
extension SmokeTest {
    /// No title bar: the window buttons sit in the sidebar's top row on either side, only that row
    /// drags the window, and the quit and swipe settings are commands.
    static func checkWindowChrome(model: BrowserModel) async throws {
        guard let controller = NSApp.windows.lazy.compactMap({ $0.windowController as? BrowserWindowController }).first,
              let window = controller.window else { return try expect(false, "the browser window is open") }
        try expect(!window.isMovableByWindowBackground, "dragging in the sidebar doesn't move the window")
        model.settings.isSidebarVisible = true
        model.settings.sidebarPosition = .leading
        try await waitUntil("window buttons sit in a left sidebar") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX < BrowserLayoutView.defaultSidebarWidth / 2
        }
        try expect(controller.chrome.topRowHeight <= 40, "the sidebar's top row is no taller than the window buttons need")
        model.settings.sidebarPosition = .trailing
        try await waitUntil("window buttons move into a right sidebar") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX > window.frame.width - BrowserLayoutView.defaultSidebarWidth
        }
        window.setContentSize(NSSize(width: window.frame.width + 40, height: window.frame.height))
        try await waitUntil("they stay there after a resize") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX > window.frame.width - BrowserLayoutView.defaultSidebarWidth
        }
        model.settings.sidebarPosition = .leading
        try await model.run(CommandInvocation(.sidebarToggle))
        try await waitUntil("hiding the sidebar hides the window buttons") { window.standardWindowButton(.closeButton)?.isHidden == true }
        controller.setSidebarPeeking(true)
        try await waitUntil("the pointer at the edge shows the sidebar and the buttons") {
            controller.chrome.isSidebarPeeking && window.standardWindowButton(.closeButton)?.isHidden == false
        }
        controller.setSidebarPeeking(false)
        try await waitUntil("they hide again when it leaves") { window.standardWindowButton(.closeButton)?.isHidden == true }
        try await model.run(CommandInvocation(.sidebarToggle))
        try expect(model.settings.isSidebarVisible && !controller.chrome.isSidebarPeeking, "showing the sidebar ends the peek")

        let confirms = model.settings.confirmsQuit
        try expect(confirms, "⌘Q asks before quitting by default")
        try await model.run(CommandInvocation(.settingsConfirmQuit))
        try expect(model.settings.confirmsQuit != confirms, "settings.confirmQuit toggles")
        try await model.run(CommandInvocation(.settingsConfirmQuit, ["enabled": .boolean(true)]))
        try expect(model.settings.confirmsQuit, "settings.confirmQuit enabled=true turns it on")

        try await model.run(CommandInvocation(.settingsSwipeNavigation, ["enabled": .boolean(false)]))
        try await waitUntil("swipe off reaches the page") { controller.swipesOnFocusedPage == false }
        try await model.run(CommandInvocation(.settingsSwipeNavigation))
        try await waitUntil("swipe on again") { controller.swipesOnFocusedPage == true }
        try expect(model.suggestions(for: "swipe").contains { $0.id.hasPrefix("command:settings.swipeNavigation") }, "⌘T finds the swipe setting")

        try expect(model.settings.searchesByMeaning, "search by meaning is on by default")
        let status = try await model.run(CommandInvocation(.searchMeaningStatus)).text
        try expect(status.contains("\"indexedPages\""), "search.meaningStatus answers JSON")
        try await model.run(CommandInvocation(.searchMeaning, ["enabled": .boolean(false)]))
        let relatedWhenOff = await model.relatedSuggestions(for: "anything at all")
        try expect(relatedWhenOff.isEmpty, "search by meaning off finds nothing")
        try await model.run(CommandInvocation(.searchMeaning))
        try expect(model.settings.searchesByMeaning, "search.meaning toggles back on")
        // Natural-language commands: a setting, and a clear refusal where Apple's model isn't there (CI).
        try await model.run(CommandInvocation(.settingsNaturalLanguage, ["enabled": .boolean(false)]))
        try expect(!model.settings.naturalLanguageCommands, "settings.naturalLanguageCommands turns it off")
        try expect(!model.suggestions(for: "close all youtube tabs").contains(where: \.isAsk), "no Ask row while it's off")
        try await model.run(CommandInvocation(.settingsNaturalLanguage))
        try expect(model.settings.naturalLanguageCommands, "and toggles it back on")
        if !OnDeviceModel.isAvailable {
            let refused = (try? await model.run(CommandInvocation(.commandBarAsk, ["text": .string("close this tab")]))) == nil
            try expect(refused && !model.assistant.isActive, "commandBar.ask refuses without Apple Intelligence and leaves the bar alone")
        }
    }
}
#endif
