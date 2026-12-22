#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Web compatibility: the user agent, error pages, Back after a nap and link hover.
extension SmokeTest {
    /// Safari's user agent by default, Chrome on one site, native error pages, and Back after a nap.
    static func checkWebCompatibility(model: BrowserModel) async throws {
        func userAgent(_ id: Tab.ID) async -> String {
            await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
                model.page(for: id).webView.evaluateJavaScript("navigator.userAgent") { result, _ in
                    continuation.resume(returning: result as? String ?? "")
                }
            }
        }
        model.openInNewTab(URL(string: "https://example.com/")!)
        guard let id = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("example.com loads") { model.state(of: id)?.title == "Example Domain" && model.state(of: id)?.isLoading == false }
        let safari = await userAgent(id)
        try expect(safari.hasSuffix("Version/\(WebEngine.safariVersion) Safari/605.1.15"), "sites see this Mac's Safari: \(safari)")

        // FairPlay (Netflix, Spotify) through EME. Reported, not required: CI Macs are virtual machines.
        let fairPlay = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let script = """
            try {
              await navigator.requestMediaKeySystemAccess('com.apple.fps', [{ initDataTypes: ['sinf', 'skd'],
                videoCapabilities: [{ contentType: 'video/mp4; codecs="avc1.42E01E"' }] }]);
              return 'available';
            } catch (error) { return 'unavailable: ' + error.name; }
            """
            model.page(for: id).webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
                continuation.resume(returning: (try? result.get()) as? String ?? "no answer")
            }
        }
        say("  · FairPlay DRM (com.apple.fps): \(fairPlay)")

        try await model.run(CommandInvocation(.userAgentSetForSite, ["identity": .string("chrome")]))
        try await waitUntil("presenting as Chrome reloads the page") { model.state(of: id)?.isLoading == false && model.state(of: id)?.title == "Example Domain" }
        try await Task.sleep(for: .milliseconds(500))
        let chrome = await userAgent(id)
        try expect(chrome.contains("Chrome/") && !chrome.contains("Version/"), "userAgent.setForSite presents as Chrome on the site: \(chrome)")
        let status = try await model.run(CommandInvocation(.userAgentStatus)).text
        try expect(status.contains("\"currentIdentity\" : \"chrome\"") && status.contains("example.com"), "userAgent.status shows the site's choice")
        try expect(model.suggestions(for: "present as").contains { $0.id.hasPrefix("command:userAgent.") }, "⌘T finds Present As")
        try await model.run(CommandInvocation(.userAgentSetForSite, ["identity": .string("default"), "site": .string("example.com")]))
        try expect(model.settings.userAgents.sites.isEmpty, "default removes the site's choice")

        // Back history survives the tab going to sleep.
        try await waitUntil("the page settles") { model.state(of: id)?.isLoading == false }
        model.go(to: "https://example.com/?second")
        try await waitUntil("a second page loads, Back is possible") { model.state(of: id)?.canGoBack == true && model.state(of: id)?.isLoading == false }
        // .invalid never resolves (RFC 2606), so this fails fast and the same everywhere.
        model.openInNewTab(URL(string: "https://koru-smoke-test.invalid/")!)
        guard let failing = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("a site that doesn't exist shows an error page", timeout: .seconds(60)) { model.state(of: failing)?.failure != nil }
        let failure = model.state(of: failing)?.failure ?? ""
        try expect(failure == "hostNotFound", "the error page says the site wasn't found (\(failure))")
        try expect(model.state(of: failing)?.url?.host == "koru-smoke-test.invalid", "the error page keeps the address that failed")
        model.page(for: failing).reload()
        try await waitUntil("Try Again shows the error again, still on the address", timeout: .seconds(60)) {
            model.state(of: failing)?.failure == "hostNotFound" && model.state(of: failing)?.isLoading == false
        }
        try await checkRefusedAddressErrorPage(model: model)

        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(!model.isAwake(id), "the first tab went to sleep")
        model.select(id)
        try await waitUntil("after waking, Back still works") { model.state(of: id)?.canGoBack == true && model.state(of: id)?.isLoading == false }
        try expect(model.state(of: id)?.url?.query == "second", "it wakes on the page it was on")
        try await checkHistoryAndLinks(model: model, tab: id)
        model.close(failing)
        model.close(id)
    }

    /// Holding Back lists the earlier page and jumps to it; pointing at a link reports its address.
    private static func checkHistoryAndLinks(model: BrowserModel, tab id: Tab.ID) async throws {
        let history = try await model.run(CommandInvocation(.pageHistory)).text
        try expect(history.contains("\"offset\" : -1"), "page.history lists the page before")
        try expect(model.commandEntries.contains { $0.invocation.id == .pageGoToHistory }, "⌘T offers Back to the earlier page")
        let page = model.page(for: id)
        var hovered: URL?
        let previous = page.onLinkHover
        page.onLinkHover = { hovered = $0 }
        _ = try await page.webView.evaluateJavaScript("document.querySelector('a').dispatchEvent(new MouseEvent('mouseover', {bubbles: true})); true")
        try await waitUntil("pointing at a link reports its address") { hovered != nil }
        page.onLinkHover = previous
        try await model.run(CommandInvocation(.pageGoToHistory, ["offset": .integer(-1)]))
        try await waitUntil("page.goToHistory goes back") { model.state(of: id)?.url?.query == nil && model.state(of: id)?.isLoading == false }
    }
}
#endif
