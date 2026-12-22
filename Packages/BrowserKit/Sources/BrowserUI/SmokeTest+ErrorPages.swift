#if DEBUG
import BrowserCore
import Foundation
import WebEngine

/// Error pages for addresses WebKit refuses outright, which used to leave the tab blank.
extension SmokeTest {
    /// Port 9 is one of the ports WebKit never connects to, so the error page can't load at the
    /// address that failed either: it loads at a stand-in (`ErrorPageAddress`), and the address bar
    /// keeps port 9, also after going Back to it.
    static func checkRefusedAddressErrorPage(model: BrowserModel) async throws {
        model.openInNewTab(URL(string: "http://127.0.0.1:9/")!)
        guard let id = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("a restricted port shows an error page", timeout: .seconds(30)) {
            model.state(of: id)?.failure != nil && model.state(of: id)?.isLoading == false && model.state(of: id)?.title.isEmpty == false
        }
        let failure = model.state(of: id)?.failure ?? ""
        try expect(failure == "badAddress", "the error page says Koru can't open the address (\(failure))")
        try expect(model.state(of: id)?.url?.port == 9, "the address bar keeps the refused address")
        let shown = await model.page(for: id).pageValue("return document.querySelector('meta[name=\"koru-error\"]') ? 'shown' : 'blank'")
        try expect(shown == "shown", "the error page is on screen, not a blank tab (\(shown ?? "no answer"))")
        model.go(to: "https://example.com/?after-refused")
        try await waitUntil("a page loads after the error page") {
            model.state(of: id)?.url?.host == "example.com" && model.state(of: id)?.isLoading == false
        }
        try await model.run(CommandInvocation(.pageBack))
        try await waitUntil("Back shows the error page again, at the refused address", timeout: .seconds(30)) {
            model.state(of: id)?.failure == "badAddress" && model.state(of: id)?.url?.port == 9 && model.state(of: id)?.isLoading == false
        }
        model.close(id)
    }
}
#endif
