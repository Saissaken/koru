#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Full screen in the window, in real WebKit: with the feature on, an element and a player in a
/// frame that go full screen on a click fill the page while the window stays as it is, the page
/// sees the usual Fullscreen API, a frame the page doesn't allow can't stretch, and leaving puts
/// everything back. Runs alone with `-SmokeOnly fullScreenInPage`.
extension SmokeTest {
    static func checkFullScreenInPage(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.featuresToggle, ["feature": .string("full-screen-in-page"), "enabled": .boolean(true)]))
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the full-screen page") }
        let page = model.page(for: tab)
        page.webView.loadHTMLString(fullScreenPage, baseURL: URL(string: "https://full-screen-test.example/"))
        try await waitUntil("the full-screen page loads") { page.webView.title == "Full screen test" && !page.webView.isLoading }

        /// Clicks a button with real mouse events, then waits for what's full screen to be `expected`.
        func click(_ text: String, expecting expected: String) async throws -> String {
            try await model.run(CommandInvocation(.pageClick, ["text": .string(text), "id": .string(tab.uuidString)]))
            var shown = ""
            for _ in 0..<20 {
                shown = await page.pageValue("""
                const shown = document.fullscreenElement;
                const rect = shown ? shown.getBoundingClientRect() : null;
                const fills = rect ? Math.round(rect.width) === innerWidth && Math.round(rect.height) === innerHeight : false;
                return [shown ? shown.id : 'none', window.changes, fills].join(',');
                """) ?? ""
                if shown.hasPrefix(expected + ",") { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            return shown
        }
        let box = try await click("Box full screen", expecting: "box")
        try expect(box == "box,1,true", "an element going full screen fills the page (\(box))")
        try expect(NSApp.windows.allSatisfy { !$0.styleMask.contains(.fullScreen) }, "the window doesn't go full screen")
        let left = await page.pageValue("""
        await document.exitFullscreen();
        return [document.fullscreenElement === null, window.changes, document.getElementById('box').getBoundingClientRect().width < innerWidth].join(',');
        """)
        try expect(left == "true,2,true", "leaving full screen puts the element back (\(left ?? "nil"))")

        let player = try await click("Player full screen", expecting: "player")
        try expect(player == "player,3,true", "a player in a frame going full screen fills the page (\(player))")
        _ = await page.pageValue("await document.exitFullscreen(); return '';")
        let ad = try await click("Ad full screen", expecting: "ad")
        try expect(ad.hasPrefix("none,"), "a frame the page doesn't allow full screen can't cover it (\(ad))")
        try await model.run(CommandInvocation(.featuresToggle, ["feature": .string("full-screen-in-page"), "enabled": .boolean(false)]))
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }

    private static let fullScreenPage = """
    <!doctype html><html><head><title>Full screen test</title></head><body>
    <script>window.changes = 0; document.addEventListener('fullscreenchange', () => { window.changes += 1; });</script>
    <div id="box" style="width: 200px; height: 60px; transform: translateX(10px)">
      <button onclick="document.getElementById('box').requestFullscreen()">Box full screen</button></div>
    <iframe id="player" allowfullscreen style="width: 320px; height: 90px" srcdoc="<button onclick='document.body.requestFullscreen()'>Player full screen</button>"></iframe>
    <iframe id="ad" style="width: 320px; height: 90px" srcdoc="<button onclick='document.body.requestFullscreen()'>Ad full screen</button>"></iframe>
    </body></html>
    """
}
#endif
