#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Video speed in real WebKit: the commands step the page's media up, down and back to 1×, and
/// answer the new speed. Runs alone with `-SmokeOnly videoSpeed`.
extension SmokeTest {
    static func checkVideoSpeed(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the speed page") }
        let page = model.page(for: tab)
        page.webView.loadHTMLString(speedPage, baseURL: URL(string: "https://video-speed-test.example/"))
        try await waitUntil("the speed page loads") { page.webView.title == "Speed test" && !page.webView.isLoading }
        var ready = ""
        for _ in 0..<50 where ready != "true" {
            ready = await page.pageValue("return String(document.querySelector('audio').readyState > 0)") ?? ""
            try await Task.sleep(for: .milliseconds(100))
        }
        try expect(ready == "true", "the test audio loads")

        func speed(_ id: CommandID) async throws -> String { try await model.run(CommandInvocation(id)).text }
        let faster = try await speed(.mediaSpeedUp)
        let fasterAgain = try await speed(.mediaSpeedUp)
        let slower = try await speed(.mediaSlowDown)
        let rate = await page.pageValue("return String(document.querySelector('audio').playbackRate)")
        let normal = try await speed(.mediaResetSpeed)
        try expect([faster, fasterAgain, slower, normal] == ["1.25×", "1.5×", "1.25×", "1×"] && rate == "1.25",
                    "speed goes up, down and back to 1× (\([faster, fasterAgain, slower, normal]), page \(rate ?? "nil"))")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
    }

    /// A second of silence, made in the page so the check needs no network.
    private static let speedPage = """
    <!doctype html><html><head><title>Speed test</title></head><body><audio></audio><script>
    const rate = 8000, samples = rate;
    const data = new DataView(new ArrayBuffer(44 + samples));
    const text = (at, s) => { for (let i = 0; i < s.length; i++) data.setUint8(at + i, s.charCodeAt(i)); };
    text(0, 'RIFF'); data.setUint32(4, 36 + samples, true); text(8, 'WAVEfmt ');
    data.setUint32(16, 16, true); data.setUint16(20, 1, true); data.setUint16(22, 1, true);
    data.setUint32(24, rate, true); data.setUint32(28, rate, true); data.setUint16(32, 1, true); data.setUint16(34, 8, true);
    text(36, 'data'); data.setUint32(40, samples, true);
    for (let i = 0; i < samples; i++) data.setUint8(44 + i, 128);
    document.querySelector('audio').src = URL.createObjectURL(new Blob([data], { type: 'audio/wav' }));
    </script></body></html>
    """
}
#endif
