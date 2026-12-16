#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

extension SmokeTest {
    /// A tab off screen can't interrupt you: its `confirm()` waits for you, with a dot on the tab,
    /// and shows when you go back. A tab that closes while one waits just drops it.
    static func checkBackgroundDialogs(model: BrowserModel) async throws {
        guard let home = model.tabs.selectedID else { return try expect(false, "a tab is open before the dialog check") }
        let page = try await openTestPage(model: model, title: "Dialog test", html: "<p>Dialogs</p>")
        guard let tab = model.tabs.selectedID, let window = page.webView.window else { return try expect(false, "the dialog test page is on screen") }

        model.select(home)
        try await waitUntil("the dialog test tab goes off screen") { page.webView.window == nil }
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
        try await waitUntil("the tab goes off screen again") { page.webView.window == nil }
        page.webView.evaluateJavaScript("setTimeout(() => alert('Bye'), 0); true", completionHandler: nil)
        try await waitUntil("its alert() waits") { model.state(of: tab)?.hasWaitingDialog == true }
        model.close(tab)
        try await Task.sleep(for: .milliseconds(300))
        try expect(window.attachedSheet == nil && NSApp.modalWindow == nil, "closing the tab drops its waiting alert")

        try await probeUnsentText(model: model)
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

    /// Prototype, not a check yet: does text typed into a page come back when its closed tab is
    /// reopened from WebKit's saved history alone? Reports what it finds and never fails.
    private static func probeUnsentText(model: BrowserModel) async throws {
        let html = """
        <input id="field"><textarea id="area"></textarea><div id="editor" contenteditable="true"></div>
        """
        let page = try await openTestPage(model: model, title: "Unsent text", html: html)
        guard let tab = model.tabs.selectedID else { return }
        for id in ["field", "area", "editor"] {
            _ = await evaluate("document.getElementById('\(id)').focus(); document.execCommand('insertText', false, 'typed \(id)')", in: page.webView, world: .page)
        }
        let read = "['field','area'].map(id => document.getElementById(id).value).concat([document.getElementById('editor').textContent]).join('|')"
        say("  · B3 probe, before closing: \(await evaluate(read, in: page.webView, world: .page))")
        say("  · B3 probe, saved history: \(page.sessionState?.count ?? 0) bytes")

        model.close(tab)
        model.reopenClosedTab()
        let reopened = model.page(for: tab)
        let loaded = try? await waitUntil("B3 probe: the tab reopens", timeout: .seconds(10)) { reopened.webView.title == "Unsent text" && !reopened.webView.isLoading }
        try await Task.sleep(for: .milliseconds(500))
        say("  · B3 probe, reopened \(loaded != nil): \(await evaluate(read, in: reopened.webView, world: .page))")

        // The same, but leaving the page first, which is when WebKit is known to save form state.
        for id in ["field", "area"] {
            _ = await evaluate("document.getElementById('\(id)').focus(); document.execCommand('insertText', false, ' again')", in: reopened.webView, world: .page)
        }
        reopened.webView.evaluateJavaScript("location.href = 'about:blank'", completionHandler: nil)
        try? await waitUntil("B3 probe: left the page", timeout: .seconds(10)) { reopened.webView.url?.absoluteString == "about:blank" && !reopened.webView.isLoading }
        reopened.webView.goBack()
        try? await waitUntil("B3 probe: back on the page", timeout: .seconds(10)) { reopened.webView.title == "Unsent text" && !reopened.webView.isLoading }
        try await Task.sleep(for: .milliseconds(500))
        say("  · B3 probe, after Back: \(await evaluate(read, in: reopened.webView, world: .page))")
        model.close(tab)
    }
}
#endif
