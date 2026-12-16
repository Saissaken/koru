import AppKit
import BrowserCore
import Foundation

/// Koru as the Mac's default browser.
extension BrowserModel {
    /// Whether web links open in this copy of Koru.
    public var isDefaultBrowser: Bool {
        guard let probe = URL(string: "https://example.com"),
              let handler = NSWorkspace.shared.urlForApplication(toOpen: probe) else { return false }
        return handler.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }

    /// Asks macOS to open http and https links in Koru. macOS shows its own confirmation.
    func makeDefaultBrowser() async throws -> CommandResult {
        if isDefaultBrowser { return CommandResult("Koru is already the default browser.") }
        let app = Bundle.main.bundleURL
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "http")
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "https")
        } catch {
            throw CommandError.unavailable("macOS didn't change the default browser. Choose Koru in System Settings › Desktop & Dock › Default web browser.")
        }
        return CommandResult(isDefaultBrowser ? "Koru is now the default browser." : "macOS is asking you to confirm.")
    }
}
