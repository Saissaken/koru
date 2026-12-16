import AppKit
import BrowserCore
import WebKit

/// The native question a site's request gets: a sheet on the page's window, like Safari's.
@MainActor
enum PermissionPrompt {
    struct Answer {
        var allow: Bool
        var remember: Bool
    }

    /// Requests waiting for an answer, so a page that asks twice gets one sheet.
    private static var pending: [String: Task<Answer, Never>] = [:]

    /// Nil when the page has no window to ask in.
    static func ask(_ request: PermissionRequest, in webView: WKWebView) async -> Answer? {
        guard let window = webView.window else { return nil }
        let key = request.site + " " + request.permissions.map(\.rawValue).joined(separator: "+")
        if let waiting = pending[key] { return await waiting.value }
        let task = Task { @MainActor in await show(request, in: window) }
        pending[key] = task
        let answer = await task.value
        pending[key] = nil
        return answer
    }

    private static func show(_ request: PermissionRequest, in window: NSWindow) async -> Answer {
        let alert = NSAlert()
        alert.messageText = message(for: request)
        alert.informativeText = request.isFromThirdPartyFrame
            ? String(localized: "The request comes from content embedded in this page. You can change this later in Settings › Websites.")
            : String(localized: "You can change this later in Settings › Websites or from the site's info.")
        if let symbol = request.permissions.first?.symbol,
           let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 40, weight: .regular)) {
            alert.icon = image
        }
        let allow = alert.addButton(withTitle: String(localized: "Allow"))
        let deny = alert.addButton(withTitle: String(localized: "Don't Allow"))
        // A page can ask at any moment, with no click, while you type in it: Return must not allow.
        allow.keyEquivalent = ""
        deny.keyEquivalent = "\r"
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Remember for this website")
        alert.suppressionButton?.state = .on
        let response = await alert.beginSheetModal(for: window)
        return Answer(allow: response == .alertFirstButtonReturn, remember: alert.suppressionButton?.state == .on)
    }

    static func message(for request: PermissionRequest) -> String {
        let site = request.site
        let set = Set(request.permissions)
        if set == [.camera, .microphone] { return String(localized: "Allow “\(site)” to use your camera and microphone?") }
        switch request.permissions.first {
        case .camera: return String(localized: "Allow “\(site)” to use your camera?")
        case .microphone: return String(localized: "Allow “\(site)” to use your microphone?")
        case .location: return String(localized: "Allow “\(site)” to use your current location?")
        case .notifications: return String(localized: "Allow “\(site)” to send you notifications?")
        // Never prompted by Koru: screen sharing shows the macOS picker; pop-ups, autoplay, JavaScript and clean links follow the site's rule.
        case .screenSharing, .popups, .autoplay, .javascript, .cleanLinks, nil: return String(localized: "Allow “\(site)”?")
        }
    }
}
