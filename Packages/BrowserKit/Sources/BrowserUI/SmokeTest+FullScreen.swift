#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Full screen in the window, in real WebKit: with the feature on, an element and a player in a
/// frame that go full screen fill the page while the window stays as it is, the page sees the
/// usual Fullscreen API, and leaving puts everything back. Runs alone with `-SmokeOnly fullScreenInPage`.
extension SmokeTest {
    static func checkFullScreenInPage(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.featuresToggle, ["feature": .string("full-screen-in-page"), "enabled": .boolean(true)]))
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the full-screen page") }
        let page = model.page(for: tab)
        page.webView.loadHTMLString(fullScreenPage, baseURL: URL(string: "https://full-screen-test.example/"))
        try await waitUntil("the full-screen page loads") { page.webView.title == "Full screen test" && !page.webView.isLoading }

        let entered = await page.pageValue("""
        const box = document.getElementById('box');
        let events = 0;
        document.addEventListener('fullscreenchange', () => { events += 1; });
        await box.requestFullscreen();
        const rect = box.getBoundingClientRect();
        return [document.fullscreenElement === box, document.fullscreenEnabled, events,
                Math.round(rect.width) === innerWidth && Math.round(rect.height) === innerHeight].join(',');
        """)
        try expect(entered == "true,true,1,true", "an element going full screen fills the page (\(entered ?? "nil"))")
        try expect(NSApp.windows.allSatisfy { !$0.styleMask.contains(.fullScreen) }, "the window doesn't go full screen")
        let left = await page.pageValue("""
        await document.exitFullscreen();
        return [document.fullscreenElement, document.getElementById('box').getBoundingClientRect().width < innerWidth].join(',');
        """)
        try expect(left == ",true", "leaving full screen puts the element back (\(left ?? "nil"))")

        let framed = await page.pageValue("""
        const frame = document.getElementById('player');
        frame.contentWindow.document.getElementById('video').requestFullscreen();
        for (let i = 0; i < 50 && document.fullscreenElement !== frame; i++) await new Promise((r) => setTimeout(r, 50));
        const rect = frame.getBoundingClientRect();
        return [document.fullscreenElement === frame, Math.round(rect.width) === innerWidth].join(',');
        """)
        try expect(framed == "true,true", "a player in a frame going full screen fills the page (\(framed ?? "nil"))")
        try await model.run(CommandInvocation(.featuresToggle, ["feature": .string("full-screen-in-page"), "enabled": .boolean(false)]))
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }

    private static let fullScreenPage = """
    <!doctype html><html><head><title>Full screen test</title></head><body>
    <div id="box" style="width: 200px; height: 100px; transform: translateX(10px)">Box</div>
    <iframe id="player" style="width: 320px; height: 180px" srcdoc="<video id='video' style='width: 100%'></video>"></iframe>
    </body></html>
    """
}
#endif
