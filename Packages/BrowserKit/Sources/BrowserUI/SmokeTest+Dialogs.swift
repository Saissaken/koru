#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

extension SmokeTest {
    /// A tab off screen can't interrupt you: its `confirm()` waits for you, with a dot on the tab,
    /// and shows when you go back. A tab that closes while one waits just drops it. (Agents'
    /// tabs answer theirs instead: `checkAgentDialogs`.)
    static func checkBackgroundDialogs(model: BrowserModel) async throws {
        guard let home = model.tabs.selectedID else { return try expect(false, "a tab is open before the dialog check") }
        let page = try await openTestPage(model: model, title: "Dialog test", html: "<p>Dialogs</p>")
        guard let tab = model.tabs.selectedID, let window = page.webView.window else { return try expect(false, "the dialog test page is on screen") }

        model.select(home)
        try await waitUntil("the dialog test tab goes off screen") { page.webView.window !== window }
        page.webView.evaluateJavaScript("setTimeout(() => { window.answer = confirm('Leave?') ? 'yes' : 'no' }, 0); true", completionHandler: nil)
        try await waitUntil("a background tab's confirm() waits, with a dot on the tab") { model.state(of: tab)?.hasWaitingDialog == true }
        try expect(window.attachedSheet == nil && NSApp.modalWindow == nil, "it doesn't show over the tab you're on")

        model.select(tab)
        try await waitUntil("going back to the tab shows it") { window.attachedSheet != nil }
        try expect(model.state(of: tab)?.hasWaitingDialog == false, "the dot goes away")
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .alertSecondButtonReturn) }
        try await waitUntil("the page gets the answer") { window.attachedSheet == nil }
        let answer = await evaluate("window.answer", in: page.webView, world: .page)
        try expect(answer == "no", "Cancel answers false (\(answer))")

        model.select(home)
        try await waitUntil("the tab goes off screen again") { page.webView.window !== window }
        page.webView.evaluateJavaScript("setTimeout(() => alert('Bye'), 0); true", completionHandler: nil)
        try await waitUntil("its alert() waits") { model.state(of: tab)?.hasWaitingDialog == true }
        model.close(tab)
        try await Task.sleep(for: .milliseconds(300))
        try expect(window.attachedSheet == nil && NSApp.modalWindow == nil, "closing the tab drops its waiting alert")

        model.select(home)
    }

    /// Opens a new tab with a page given inline, so no network is needed.
    private static func openTestPage(model: BrowserModel, title: String, html: String) async throws -> PageController {
        let page = Data("<!doctype html><title>\(title)</title>\(html)".utf8).base64EncodedString()
        guard let url = URL(string: "data:text/html;base64,\(page)") else { throw Failure(description: "a page for \(title)") }
        let previous = model.tabs.selectedID
        model.openInNewTab(url)
        guard let tab = model.tabs.selectedID, tab != previous else { throw Failure(description: "a tab opens for \(title)") }
        let controller = model.page(for: tab)
        try await waitUntil("\(title) loads") { controller.webView.title == title && !controller.webView.isLoading }
        return controller
    }
}
#endif
