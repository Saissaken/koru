#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// The web compatibility suite: what pages can use in Koru, and sign-in popups.
/// See docs/audits/COMPAT_AUDIT.md.
extension SmokeTest {
    static func checkWebPlatform(model: BrowserModel) async throws {
        model.openInNewTab(URL(string: "https://example.com/?platform")!)
        guard let id = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("example.com loads over HTTPS") { model.state(of: id)?.title == "Example Domain" && model.state(of: id)?.isLoading == false }
        try await checkPlatformFeatures(model.page(for: id))
        // WebKit finds these by selector; a typo would silently bring back the old refusals.
        let page = model.page(for: id)
        try expect(page.responds(to: Selector(("_webView:requestDisplayCapturePermissionForOrigin:initiatedByFrame:withSystemAudio:decisionHandler:"))),
                   "pages can ask to share the screen")
        try expect(PageController.appliesSitePolicies, "pop-up and autoplay rules reach WebKit per site")
        try expect(page.responds(to: Selector(("_webView:printFrame:pdfFirstPageSize:completionHandler:"))), "the page's Print button reaches Koru")
        try await checkSignInPopup(model: model, opener: id)
        model.close(id)
    }

    /// Every feature in `WebPlatformProbe`: report what the page sees, fail on a required one missing.
    private static func checkPlatformFeatures(_ page: PageController) async throws {
        let answer = await page.pageValue(WebPlatformProbe.script).flatMap(WebPlatformProbe.parse)
        try expect(answer != nil, "the web platform probe answers")
        guard let answer else { return }
        for feature in WebPlatformProbe.features {
            let mark = answer[feature.id] == true ? "✓" : (feature.requiredSince == nil ? "·" : "✗")
            say("    \(mark) \(feature.id): \(feature.usedFor)")
        }
        let safari = WebPlatformProbe.major(of: WebEngine.safariVersion)
        let missing = WebPlatformProbe.missing(in: answer, safariMajor: safari).map(\.id)
        try expect(missing.isEmpty, "pages have every feature Safari \(safari) has (missing: \(missing.joined(separator: ", ")))")
    }

    /// A sign-in popup: opens in a tab with `window.opener`, and `window.close()` closes only that
    /// tab and goes back to the page that opened it. It used to close the whole window.
    private static func checkSignInPopup(model: BrowserModel, opener: Tab.ID) async throws {
        let tabCount = model.tabs.tabs.count
        let opened = await model.page(for: opener).pageValue("""
        window.koruPopup = window.open('https://example.com/?signin', 'signin', 'width=480,height=640');
        return String(!!window.koruPopup);
        """)
        try expect(opened == "true", "window.open returns the popup")
        try await waitUntil("the popup opens as a tab") { model.tabs.tabs.count == tabCount + 1 && model.tabs.selectedID != opener }
        guard let popup = model.tabs.selectedID else { return }
        try await waitUntil("the popup loads") { model.state(of: popup)?.title == "Example Domain" && model.state(of: popup)?.isLoading == false }
        let hasOpener = await model.page(for: popup).pageValue("return String(window.opener !== null)")
        try expect(hasOpener == "true", "the popup keeps window.opener, which sign-in flows need")

        _ = await model.page(for: opener).pageValue("window.koruPopup.close(); return 'closed';")
        try await waitUntil("window.close() closes the popup's tab") { model.tabs.tab(popup) == nil }
        try expect(model.tabs.selectedID == opener, "closing the popup goes back to the page that opened it")
        try expect(NSApp.windows.contains(where: \.isVisible), "the browser window stays open")
        try expect(model.tabs.tab(opener) != nil, "the opener tab stays open")
    }
}
#endif
