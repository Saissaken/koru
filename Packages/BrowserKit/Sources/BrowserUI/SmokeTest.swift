#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Launch with `-SmokeTest YES` to drive the real app end to end and exit with 0 or 1.
/// CI uses it so every change is checked in a running browser, not only compiled.
@MainActor
enum SmokeTest {
    /// Benchmarks, screenshots, the walkthrough and the site sweep use the same throwaway storage, so they start from a first launch too.
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "SmokeTest") || PerformanceRun.isRequested || UXScreenshots.isRequested || Walkthrough.isRequested
            || SiteSweepRun.isRequested
    }

    static func storageDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SmokeTest-\(UUID().uuidString)", isDirectory: true)
    }

    /// Unbuffered, so a run that CI stops still shows how far it got.
    static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func check(model: BrowserModel) async throws {
        try expect(model.tabs.isEmpty && model.commandBar?.mode == .newTab, "first launch opens the command bar, no blank tab")

        try perform(model, "example.com", expecting: "open")
        try await waitUntil("example.com loads") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.newTab()
        try expect(model.commandBar != nil, "⌘T opens the command bar")
        let typing = try? await waitUntil("the search field has the keyboard", timeout: .seconds(3)) {
            NSApp.windows.contains { $0.firstResponder is NSTextView && $0.isVisible }
        }
        say("  · ⌘T search field focused: \(typing != nil)")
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
        try await checkDarkPages(model: model)
        try await checkAdBlock(model: model)
        try await checkExtensions(model: model)
        try await checkDownloads(model: model)
        try await checkCookieBanners(model: model)
        try await checkWebRTCProtection(model: model)
        try await checkTrackingPrevention(model: model)
        try await checkHideElements(model: model)
        try await checkCommands(model: model)
        try await checkShortcuts(model: model)
        try await checkPermissions(model: model)
        try await checkHistory(model: model)
        try await checkSplit(model: model)
        try await checkFavoritesAndSleep(model: model)
        try await checkProfiles(model: model)
        try await checkReorder(model: model)
        try await checkSiteRules(model: model)
        try await checkFreezeWatchdog(model: model)
        try await checkBackgroundThrottling(model: model)
    }

    /// Runs JavaScript and describes the result, for checks and failure messages.
    static func evaluate(_ source: String, in webView: WKWebView, world: WKContentWorld) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.evaluateJavaScript(source, in: nil, in: world) { result in
                switch result {
                case .success(let value): continuation.resume(returning: "\(value)")
                case .failure(let error): continuation.resume(returning: "error: \(error.localizedDescription)")
                }
            }
        }
    }

    /// Types into the command bar and presses Enter on the first suggestion, as a person would.
    static func perform(_ model: BrowserModel, _ text: String, expecting kind: String) throws {
        guard let first = model.suggestions(for: text).first else { return try expect(false, "suggestions for \(text)") }
        try expect(first.id.hasPrefix(kind + ":"), "\"\(text)\" suggests \(kind) first")
        model.perform(first)
        try expect(model.commandBar == nil, "Enter closes the command bar")
    }

    static func expect(_ condition: Bool, _ what: String) throws {

        say(condition ? "  ✓ \(what)" : "  ✗ \(what)")
        if !condition { throw Failure(description: what) }
    }

    /// The model the run drives, so a wait that times out can say what the pages were doing.
    static weak var diagnosticsModel: BrowserModel?

    static func waitUntil(_ what: String, timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline {
                sayPageStates()
                try expect(false, what)
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        try expect(true, what)
    }

    /// Every open tab's address, title and loading state, to tell a slow network from a stuck page.
    static func sayPageStates() {
        guard let model = diagnosticsModel else { return }
        for tab in model.tabs.tabs.prefix(12) {
            guard let state = model.state(of: tab.id) else {
                say("    tab \(tab.displayTitle): not loaded")
                continue
            }
            let url = state.url?.absoluteString ?? "none"
            say("    tab \(url) title \"\(state.title)\" loading \(state.isLoading) progress \(state.progress) failure \(state.failure ?? "none")")
            if let page = model.session.pages[tab.id] {
                say("      webView loading \(page.webView.isLoading) progress \(page.webView.estimatedProgress) in window \(page.webView.window != nil)")
                for event in page.navigationTrace { say("      \(event)") }
            }
        }
    }
}
#endif
