#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Sleeping tabs stay readable: a tab put to sleep gets a PDF copy of its page, shown when it's
/// opened again until `tabs.showLivePage`. Runs alone with `-SmokeOnly sleepingCopy`.
extension SmokeTest {
    static func checkSleepingCopy(model: BrowserModel) async throws {
        let before = model.tabs.selectedID
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID, tab != before else { return try expect(false, "a tab opens for the copy page") }
        let page = model.page(for: tab)
        let ready = ContinuousClock.now + .seconds(5)
        while page.webView.isLoading, ContinuousClock.now < ready { try await Task.sleep(for: .milliseconds(100)) }
        page.webView.loadHTMLString(copyPage, baseURL: URL(string: "https://sleeping-copy-test.example/"))
        try await waitUntil("the copy page loads") { page.webView.title == "Copy test" && !page.webView.isLoading }

        // Another tab on screen, so the copy page sleeps in the background, like after hibernation.
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let other = model.tabs.selectedID, other != tab else { return try expect(false, "a second tab opens") }
        try await model.run(CommandInvocation(.tabsSleep, ["id": .string(tab.uuidString)]))
        try expect(!model.session.isAwake(tab), "the tab sleeps")
        try await waitUntil("the sleeping tab gets its copy", timeout: .seconds(20)) { model.session.sleepingCopies.hasCopy(tab) }

        model.select(tab)
        _ = model.page(for: tab)
        let copy = model.sleepingCopy(for: tab)
        try expect(copy != nil, "opening the tab shows its copy")
        let size = copy.flatMap { try? $0.file.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0
        try expect(size > 1000, "the copy is a PDF of the page (\(size) bytes)")
        try await model.run(CommandInvocation(.tabsShowLivePage))
        try expect(model.sleepingCopy(for: tab) == nil, "tabs.showLivePage shows the live page")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(other.uuidString)]))
    }

    /// A page longer than the window, so the copy has something to scroll.
    private static let copyPage = """
    <!doctype html><html><head><title>Copy test</title></head><body>
    <h1>Copy test</h1><div style="height: 4000px; background: linear-gradient(white, lightblue)">A long page.</div>
    </body></html>
    """
}
#endif
