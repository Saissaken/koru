#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// The lock and certificate checks.
extension SmokeTest {
    /// The lock: HTTPS is secure with a certificate, HTTP warns, a bad certificate is refused and named.
    static func checkSiteSecurity(model: BrowserModel) async throws {
        func info() async throws -> SiteInfo {
            let text = try await model.run(CommandInvocation(.siteInfo)).text
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(SiteInfo.self, from: Data(text.utf8))
        }
        try await model.run(CommandInvocation(.tabsNew, ["text": .string("https://example.com")]))
        try await waitUntil("example.com loads over HTTPS") { model.tabs.selectedID.flatMap(model.state(of:))?.isLoading == false && model.tabs.selected?.displayTitle == "Example Domain" }
        let secure = try await info()
        try expect(secure.connection == .secure, "an HTTPS site is secure (\(secure.connection))")
        try expect(secure.certificate?.subject.isEmpty == false, "site.info names who the certificate was issued to")
        try expect(model.isSiteInfoShown, "site.info from the command bar shows the popover")
        model.isSiteInfoShown = false

        // Privacy: tracking parameters come off, and macOS 27 sends Global Privacy Control.
        // In a tab of its own, closed after, so the HTTP check below starts as it did before.
        try await model.run(CommandInvocation(.tabsNew, ["text": .string("https://example.com/?utm_source=koru&fbclid=smoke")]))
        try await waitUntil("a link with tracking parameters loads without them") { model.selectedPage?.webView.url?.absoluteString == "https://example.com/" }
        let gpc = try await model.selectedPage?.webView.evaluateJavaScript("navigator.globalPrivacyControl === true") as? Bool
        try expect(gpc == WebEngine.sendsGlobalPrivacyControl, "Global Privacy Control matches what this macOS supports (\(WebEngine.sendsGlobalPrivacyControl))")
        if let preferences = model.selectedPage?.webView.configuration.preferences {
            let near60 = WebEngine.rendersNear60FPS(preferences)
            say("  · pages draw near 60 fps: \(near60.map { String($0) } ?? "not in this WebKit")")
            try expect(near60 != false, "pages draw near 60 fps on 120 Hz displays")
        }
        if let privacyTab = model.tabs.selectedID {
            try await model.run(CommandInvocation(.tabsClose, ["id": .string(privacyTab.uuidString)]))
        }

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("http://example.com/")]))
        try await waitUntil("an HTTP address loads") {
            guard let state = model.tabs.selectedID.flatMap(model.state(of:)) else { return false }
            return !state.isLoading && state.url?.host == "example.com"
        }
        let plain = try await info()
        // WebKit may upgrade a known site to HTTPS on its own; then the lock must say secure.
        let scheme = model.selectedPage?.webView.url?.scheme ?? ""
        say("    HTTP page ended at \(model.selectedPage?.webView.url?.absoluteString ?? "nothing")")
        try expect(plain.connection == (scheme == "http" ? .notSecure : .secure), "the lock matches the address's scheme (\(scheme): \(plain.connection))")

        // CI serves a self-signed certificate on this Mac (`-SmokeBadCertificateURL`), so the check
        // doesn't depend on a site on the internet.
        let badCertificate = UserDefaults.standard.string(forKey: "SmokeBadCertificateURL") ?? "https://expired.badssl.com"
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string(badCertificate)]))
        try await waitUntil("a certificate WebKit doesn't trust is refused") { model.tabs.selectedID.flatMap(model.state(of:))?.certificateProblem != nil }
        let broken = try await info()
        try expect(broken.connection == .certificateError && broken.certificateProblem != nil, "the address warns about the bad certificate (\(broken.certificateProblem.map { String($0.rawValue) } ?? "none"))")
        try await model.run(CommandInvocation(.siteVisitAnyway))
        try await waitUntil("Visit Anyway opens the site and the lock still warns") {
            model.tabs.selectedID.flatMap(model.state(of:))?.security == .certificateBypassed
        }

        do {
            try await model.run(CommandInvocation(.tabsOpen, ["text": .string("file:///etc/hosts")]), from: .agent("Smoke"))
            try expect(false, "agents can't open files")
        } catch is CommandError {
            try expect(true, "agents can't open files")
        }
        model.closeSelected()
    }
}
#endif
