import AppKit
import BrowserCore
import WebKit

extension PageController: WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Must return a web view built from `configuration` so popups keep `window.opener` (sign-in flows need it).
        // Only clicked target=_blank links may go to another profile; scripted popups stay here.
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url, opensLinkElsewhere?(url) == true {
            return nil
        }
        guard let onOpenNewPage, mayOpenWindow(for: navigationAction) else { return nil }
        // A popup of an agent's page would inherit running at full speed while hidden, for life.
        if configuration.preferences.inactiveSchedulingPolicy == .none,
           let preferences = configuration.preferences.copy() as? WKPreferences {
            preferences.inactiveSchedulingPolicy = .suspend
            configuration.preferences = preferences
        }
        let page = PageController(configuration: configuration)
        lastOpenedWindow = Date()
        onOpenNewPage(page, false)
        return page.webView
    }

    /// Whether the page keeps running at full speed while it isn't on screen, as agents need
    /// while they work. Otherwise WebKit suspends hidden pages' timers and animations.
    public var runsWhileHidden: Bool {
        get { webView.configuration.preferences.inactiveSchedulingPolicy == .none }
        set { webView.configuration.preferences.inactiveSchedulingPolicy = newValue ? .none : .suspend }
    }

    /// The page closed itself with `window.close()`, which WebKit allows only for windows a script
    /// opened, like a sign-in popup when it's done. Only its tab closes, never the window.
    public func webViewDidClose(_ webView: WKWebView) {
        onClose?()
    }

    // alert, confirm and prompt: PageController+Dialogs.swift.
    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await pageAlert(message, from: frame)
    }

    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await pageConfirm(message, from: frame)
    }

    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                        initiatedByFrame frame: WKFrameInfo) async -> String? {
        await pagePrompt(prompt, defaultText: defaultText, from: frame)
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        // A tab nobody sees (an agent's, or one in a borrowed window) would put a panel in front
        // of the whole app, or in a window nobody can reach. Agents can't choose files.
        guard isOnScreen else { return nil }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        if !parameters.allowsDirectories, let types = Self.acceptedTypes(of: parameters) {
            panel.allowedContentTypes = types
        }
        guard let window = webView.window else { return nil }
        let response = await panel.beginSheetModal(for: window)
        return response == .OK ? panel.urls : nil
    }

    // MARK: Permissions

    public func webView(
        _ webView: WKWebView,
        decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
        initiatedBy frame: WKFrameInfo,
        type: WKMediaCaptureType
    ) async -> WKPermissionDecision {
        let permissions: [SitePermission] = switch type {
        case .camera: [.camera]
        case .microphone: [.microphone]
        case .cameraAndMicrophone: [.camera, .microphone]
        @unknown default: [.camera, .microphone]
        }
        let request = permissionRequest(permissions, origin: origin, frame: frame)
        return await decide(request) ? .grant : .deny
    }

    /// Location. Public in WebKit from macOS 27; named by its selector so it builds with older
    /// SDKs too. Earlier systems never call it.
    @objc(webView:requestGeolocationPermissionForOrigin:initiatedByFrame:decisionHandler:)
    public func webView(
        _ webView: WKWebView,
        requestGeolocationPermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        let request = permissionRequest([.location], origin: origin, frame: frame)
        Task { @MainActor in
            decisionHandler(await decide(request) ? .grant : .deny)
        }
    }

    private func permissionRequest(_ permissions: [SitePermission], origin: WKSecurityOrigin, frame: WKFrameInfo) -> PermissionRequest? {
        guard let site = SitePermissionStore.requestingSite(host: origin.host, port: origin.port, scheme: origin.protocol) else { return nil }
        return PermissionRequest(
            site: site,
            permissions: permissions,
            isVisible: webView.window?.isVisible == true,
            isFromThirdPartyFrame: !frame.isMainFrame && SitePermissionStore.site(of: webView.url) != site,
            hasUserGesture: UserInputTracker.hadRecentInput(in: webView)
        )
    }

    private func decide(_ request: PermissionRequest?) async -> Bool {
        guard let request, let onPermissionRequest else { return false }
        return await onPermissionRequest(request)
    }

    func present(_ alert: NSAlert, in webView: WKWebView) async -> NSApplication.ModalResponse {
        // Only as a sheet on the page's own window: a background page's question is declined,
        // never shown app-modal over whatever the user is doing.
        guard let window = webView.window else { return .abort }
        return await alert.beginSheetModal(for: window)
    }
}
