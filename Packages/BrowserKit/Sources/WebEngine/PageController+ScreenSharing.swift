import WebKit

/// Screen sharing (`getDisplayMedia`) for calls in Meet, Zoom, Teams and Discord.
///
/// WebKit's public delegate covers only the camera and the microphone. Once an app answers that
/// one, which Koru does for its own prompt, WebKit refuses every screen share without showing
/// anything, unless the app also answers this delegate method (WebKit bug 271688). It has no
/// public name yet, so it is declared by its selector, like the location prompt. The answer only
/// lets macOS show its own picker: the person still chooses a screen or a window, or cancels.
extension PageController {
    /// `WKDisplayCapturePermissionDecision`: 0 deny, 1 show the screen picker.
    private enum DisplayCaptureDecision: Int {
        case deny = 0
        case screenPrompt = 1
    }

    @objc(_webView:requestDisplayCapturePermissionForOrigin:initiatedByFrame:withSystemAudio:decisionHandler:)
    public func webView(
        _ webView: WKWebView,
        requestDisplayCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        withSystemAudio: Bool,
        decisionHandler: @escaping @MainActor @Sendable (Int) -> Void
    ) {
        // A tab nobody sees (an agent's) never shares the screen.
        let decision: DisplayCaptureDecision = webView.window?.isVisible == true ? .screenPrompt : .deny
        decisionHandler(decision.rawValue)
    }
}
