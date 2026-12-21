#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Background tabs that burn CPU, in the real sandboxed app: Koru can read a web process's
/// processor time, a page in a loop shows up in it, and the notice and the sleep work on a page
/// that never answers. Runs alone with `-SmokeOnly cpuWatch`.
extension SmokeTest {
    static func checkCPUWatch(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let busy = model.tabs.selectedID else { return try expect(false, "a tab opens for the busy page") }
        let page = model.page(for: busy)
        page.webView.loadHTMLString(busyPage, baseURL: URL(string: "https://cpu-test.example/"))
        try await waitUntil("the busy page loads") { page.webView.title == "CPU test" }
        try expect(page.webProcessID != nil, "WebKit says which process draws a page")

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let shown = model.tabs.selectedID, shown != busy else { return try expect(false, "a second tab comes on screen") }
        try await Task.sleep(for: .seconds(2))
        let first = model.cpuReadings()[busy]
        say("  · processor time of the busy tab: \(first.map { String(format: "%.2f s", $0) } ?? "none")")
        guard let first else { return try expect(false, "the sandbox lets Koru read a background tab's processor time") }
        try await Task.sleep(for: .seconds(3))
        let used = (model.cpuReadings()[busy] ?? first) - first
        say("  · used in 3 s: \(String(format: "%.2f s", used))")
        try expect(used >= 1.5, "a page in a loop keeps a core busy while in the background")
        try expect(model.cpuReadings()[shown] == nil, "the tab on screen is never blamed")

        await model.act(on: [.notice(busy)])
        try expect(model.toast?.text.contains("CPU test") == true, "a notice names the tab (\(model.toast?.text ?? "none"))")
        await model.act(on: [.sleep(busy)])
        try expect(!model.isAwake(busy), "the tab goes to sleep, though its page never answers")
        for id in [busy, shown] { try await model.run(CommandInvocation(.tabsClose, ["id": .string(id.uuidString)])) }
    }

    /// Starts an endless loop a second after it loads, once its title is in.
    private static let busyPage = """
    <!doctype html><html><head><title>CPU test</title></head><body><p>CPU test</p>
    <script>setTimeout(() => { for (;;) {} }, 1000)</script></body></html>
    """
}
#endif
