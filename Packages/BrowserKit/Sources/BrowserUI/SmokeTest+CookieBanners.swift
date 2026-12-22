#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Cookie banners rejected by Autoconsent.
extension SmokeTest {
    /// Loads a page with a Cookiebot banner: Autoconsent finds it through Cookiebot's page API
    /// (a snippet Koru runs in the page) and clicks Decline. Then a site is skipped and rejected again.
    static func checkCookieBanners(model: BrowserModel) async throws {
        struct Entry: Decodable {
            var site: String
            var cmp: String
            var outcome: String
        }
        struct Status: Decodable {
            var isEnabled: Bool
            var engine: String
            var recent: [Entry]
            var skippedSites: [String]
        }
        func status() async throws -> Status {
            try JSONDecoder().decode(Status.self, from: Data(try await model.run(CommandInvocation(.cookieBannersStatus)).text.utf8))
        }
        try expect(model.features.contains { $0.id == "cookie-banners" }, "cookie banner rejection is built in")
        let initial = try await status()
        try expect(initial.isEnabled && initial.engine.hasPrefix("DuckDuckGo Autoconsent"), "it's on by default, with Autoconsent bundled (\(initial.engine))")

        // Loaded as if from an https site, so no server or network is needed.
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the test page") }
        let webView = model.page(for: tab).webView
        // Let the blank page finish first, so it can't replace the test page.
        let ready = ContinuousClock.now + .seconds(5)
        while webView.isLoading, ContinuousClock.now < ready { try await Task.sleep(for: .milliseconds(100)) }
        webView.loadHTMLString(cookieBannerPage, baseURL: URL(string: "https://cookie-banner-test.example/"))
        try await waitUntil("the test page loads") { webView.title == "Cookie banner test" && !webView.isLoading }
        let world = await evaluate("typeof koruCookieBanners + ' ' + typeof webkit.messageHandlers.koruCookieBanners", in: webView, world: .world(name: "koru.cookie-banners"))
        try expect(world == "object object", "Autoconsent runs in its own script world (\(world))")
        let deadline = ContinuousClock.now + .seconds(20)
        var current = try await status()
        while !current.recent.contains(where: { $0.outcome == "rejected" }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(300))
            current = try await status()
        }
        let seen = current.recent.map { "\($0.site) \($0.cmp) \($0.outcome)" }
        let inPage = await evaluate("document.getElementById('state').textContent + ' declined=' + Cookiebot.declined", in: webView, world: .page)
        let engineState = await evaluate("typeof koruAutoconsent === 'object' ? JSON.stringify(koruAutoconsent.state) : 'not started: ' + globalThis.koruCookieBannersError", in: webView, world: .world(name: "koru.cookie-banners"))
        let probe = await callAsync("return await webkit.messageHandlers.koruCookieBanners.postMessage({type: 'eval', code: '(() => !!window.Cookiebot)()'})",
                                    in: webView, world: .world(name: "koru.cookie-banners"))
        try expect(current.recent.contains { $0.site == "cookie-banner-test.example" && $0.cmp == "Cybotcookiebot" && $0.outcome == "rejected" },
                   "a Cookiebot banner is rejected (reported: \(seen); page: \(inPage); eval probe: \(probe); state: \(engineState))")
        let page = try await model.run(CommandInvocation(.pageRead, ["id": .string(tab.uuidString)])).text
        try expect(page.contains("Declined"), "Decline was clicked in the page")
        let onPage = model.pageBadge(featureID: "cookie-banners")?.count
        try expect((onPage ?? 0) >= 1, "the address counts the banner handled on the page (\(onPage.map(String.init) ?? "no badge"))")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
        try expect(model.tabs.tabs.count == count, "the test page closes")

        try await model.run(CommandInvocation(.cookieBannersToggleForSite, ["site": .string("www.example.com"), "enabled": .boolean(false)]))
        let skipped = try await status().skippedSites
        try expect(skipped == ["example.com"], "cookieBanners.toggleForSite leaves a site alone")
        try await model.run(CommandInvocation(.cookieBannersToggleForSite, ["site": .string("example.com")]))
        let after = try await status().skippedSites
        try expect(after.isEmpty, "running it again rejects banners there again")
        try expect(model.suggestions(for: "cookie banners").contains { $0.id.hasPrefix("command:cookieBanners.toggleForSite") }, "⌘T finds cookie banners")
    }

    private static func callAsync(_ body: String, in webView: WKWebView, world: WKContentWorld) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.callAsyncJavaScript(body, arguments: [:], in: nil, in: world) { result in
                switch result {
                case .success(let value): continuation.resume(returning: "\(value)")
                case .failure(let error): continuation.resume(returning: "error: \(error)")
                }
            }
        }
    }

    /// Cookiebot's page API, as far as Autoconsent's rule uses it, and its dialog.
    private static let cookieBannerPage = """
    <!doctype html><html><head><title>Cookie banner test</title><script>
    window.Cookiebot = { hasResponse: false, dialog: { visible: true }, declined: false };
    </script></head><body><p id="state">Waiting</p>
    <div id="CybotCookiebotDialog" style="position:fixed;bottom:0;left:0;right:0;height:120px;background:#eee">
    We use cookies <button id="CybotCookiebotDialogBodyButtonDecline" onclick="Cookiebot.declined = true; Cookiebot.hasResponse = true; Cookiebot.dialog.visible = false; document.getElementById('CybotCookiebotDialog').remove(); document.getElementById('state').textContent = 'Declined'">Decline</button>
    </div></body></html>
    """
}
#endif
