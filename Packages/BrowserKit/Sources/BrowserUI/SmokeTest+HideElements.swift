#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebKit

/// Hide an element in real WebKit: a selector hides what it matches on that site, it stays hidden
/// after a reload, the page can't see the list, and Show Hidden Elements brings it back at once.
extension SmokeTest {
    static func checkHideElements(model: BrowserModel) async throws {
        struct Status: Decodable {
            var isEnabled: Bool
            var selectors: [String]
        }
        let site = "hide-test.example"
        func status() async throws -> Status {
            let text = try await model.run(CommandInvocation(.siteHiddenElements, ["site": .string(site)])).text
            return try JSONDecoder().decode(Status.self, from: Data(text.utf8))
        }
        let initial = try await status()
        try expect(initial.isEnabled && initial.selectors.isEmpty, "Hide elements is on by default, with nothing hidden")

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the hide page") }
        let page = model.page(for: tab)
        func load() async throws {
            let ready = ContinuousClock.now + .seconds(5)
            while page.webView.isLoading, ContinuousClock.now < ready { try await Task.sleep(for: .milliseconds(100)) }
            page.webView.loadHTMLString(hidePage, baseURL: URL(string: "https://\(site)/"))
            try await waitUntil("the hide page loads") {
                page.webView.title == "Hide test" && !page.webView.isLoading && model.currentURL?.host == site
            }
        }
        let shown = "return ['promo', 'keep'].map((id) => getComputedStyle(document.getElementById(id)).display).join(',') + ',' + typeof __koruHideElements"
        try await load()
        let before = await page.pageValue(shown)
        try expect(before == "block,block,undefined", "both boxes show at first (\(before ?? "nil"))")

        try await model.run(CommandInvocation(.pageHideElement, ["selector": .string("#promo")]))
        let hidden = await page.pageValue(shown)
        try expect(hidden == "none,block,undefined", "page.hideElement hides only what matches, and the page can't see the list (\(hidden ?? "nil"))")
        let listed = try await status().selectors
        try expect(listed == ["#promo"], "site.hiddenElements lists it (\(listed))")
        let missing = try? await model.run(CommandInvocation(.pageHideElement, ["selector": .string("#nothing-here")]))
        try expect(missing == nil, "a selector that matches nothing is refused")

        try await load()
        let reloaded = await page.pageValue(shown)
        try expect(reloaded == "none,block,undefined", "it stays hidden after a reload (\(reloaded ?? "nil"))")

        try await model.run(CommandInvocation(.siteUnhideAll))
        let deadline = ContinuousClock.now + .seconds(5)
        var unhidden = await page.pageValue(shown)
        while unhidden != "block,block,undefined", ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
            unhidden = await page.pageValue(shown)
        }
        try expect(unhidden == "block,block,undefined", "Show Hidden Elements shows it again without a reload (\(unhidden ?? "nil"))")
        let after = try await status().selectors
        try expect(after.isEmpty, "site.unhideAll forgets the site's list")
        try expect(model.suggestions(for: "hide element").contains { $0.id.hasPrefix("command:page.hideElement") }, "⌘T finds Hide an Element")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }

    private static let hidePage = """
    <!doctype html><html><head><title>Hide test</title></head><body>
    <div id="promo" class="promo">Subscribe to our newsletter</div><div id="keep">The article</div>
    </body></html>
    """
}
#endif
