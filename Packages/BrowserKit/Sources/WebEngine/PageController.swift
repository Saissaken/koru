import AppKit
import WebKit

/// Live state of a page, published to the UI.
public struct PageState: Equatable, Sendable {
    public var url: URL?
    public var title: String = ""
    public var isLoading = false
    public var progress: Double = 0
    public var canGoBack = false
    public var canGoForward = false
    /// The page's own icon, once it finished loading.
    public var iconURL: URL?
}

/// Owns one WKWebView: one tab. Knows nothing about tabs or windows.
@MainActor
public final class PageController: NSObject {
    public let webView: WKWebView
    public private(set) var state = PageState()

    /// Called whenever `state` changes.
    public var onStateChange: ((PageState) -> Void)?
    /// A page asked for a new tab (⌘-click, target=_blank, window.open).
    /// The handler must adopt the given controller as a new tab.
    public var onOpenNewPage: ((PageController, _ inBackground: Bool) -> Void)?
    /// Asked before a clicked link opens. Returning true means the browser opened it somewhere
    /// else, like another profile, and this page cancels it.
    public var opensLinkElsewhere: ((URL) -> Bool)?

    private var observations: [NSKeyValueObservation] = []
    private var iconURL: URL?

    public init(configuration: WKWebViewConfiguration) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.isInspectable = true
        webView.underPageBackgroundColor = .windowBackgroundColor
        observeWebView()
    }

    public func load(_ url: URL) {
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    public func reload() { webView.reload() }

    /// The page's visible text, for agents. Runs in its own script world, so the page can't intercept it.
    public func visibleText(limit: Int = 200_000) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.evaluateJavaScript("document.body ? document.body.innerText : ''", in: nil, in: .defaultClient) { result in
                let text = (try? result.get()) as? String ?? ""
                continuation.resume(returning: String(text.prefix(limit)))
            }
        }
    }
    public func goBack() { webView.goBack() }
    public func goForward() { webView.goForward() }
    public func stopLoading() { webView.stopLoading() }

    public func zoom(by step: Double) {
        webView.pageZoom = min(max(webView.pageZoom + step, 0.5), 3)
    }

    public func resetZoom() { webView.pageZoom = 1 }

    private func observeWebView() {
        let refresh: @MainActor () -> Void = { [weak self] in self?.refreshState() }
        observations = [
            webView.observe(\.url) { _, _ in MainActor.assumeIsolated(refresh) },
            webView.observe(\.title) { _, _ in MainActor.assumeIsolated(refresh) },
            webView.observe(\.isLoading) { _, _ in MainActor.assumeIsolated(refresh) },
            webView.observe(\.estimatedProgress) { _, _ in MainActor.assumeIsolated(refresh) },
            webView.observe(\.canGoBack) { _, _ in MainActor.assumeIsolated(refresh) },
            webView.observe(\.canGoForward) { _, _ in MainActor.assumeIsolated(refresh) },
        ]
    }

    private func refreshState() {
        let next = PageState(
            url: webView.url,
            title: webView.title ?? "",
            isLoading: webView.isLoading,
            progress: webView.estimatedProgress,
            canGoBack: webView.canGoBack,
            canGoForward: webView.canGoForward,
            iconURL: iconURL
        )
        guard next != state else { return }
        state = next
        onStateChange?(next)
    }

    /// Whether the page is doing something you'd notice if it went to sleep.
    public func isBusy() async -> Bool {
        if webView.cameraCaptureState == .active || webView.microphoneCaptureState == .active { return true }
        return await webView.requestMediaPlaybackState() == .playing
    }

    /// Finds the largest declared icon, in an isolated world so the page can't interfere.
    private func findIcon() {
        let script = """
        (() => {
          let best = null, bestSize = -1;
          for (const link of document.querySelectorAll("link[rel~='icon'], link[rel='apple-touch-icon']")) {
            const declared = parseInt(((link.sizes && link.sizes.value) || '').split('x')[0]);
            const size = declared || (link.rel.includes('apple') ? 180 : 32);
            if (size > bestSize && size <= 512) { bestSize = size; best = link.href; }
          }
          return best || new URL('/favicon.ico', location.href).href;
        })()
        """
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            guard case .success(let value) = result, let string = value as? String, let url = URL(string: string) else { return }
            MainActor.assumeIsolated {
                guard let self, self.iconURL != url else { return }
                self.iconURL = url
                self.refreshState()
            }
        }
    }

    private func openInNewPage(_ request: URLRequest, inBackground: Bool) {
        guard let onOpenNewPage else { return }
        let page = PageController(configuration: webView.configuration)
        onOpenNewPage(page, inBackground)
        page.webView.load(request)
    }
}

extension PageController: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           let url = navigationAction.request.url, opensLinkElsewhere?(url) == true {
            return .cancel
        }
        // ⌘-click opens a background tab, ⌘⇧-click a foreground one, like Safari.
        if navigationAction.navigationType == .linkActivated, navigationAction.modifierFlags.contains(.command) {
            openInNewPage(navigationAction.request, inBackground: !navigationAction.modifierFlags.contains(.shift))
            return .cancel
        }
        return .allow
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        // Downloads arrive in a later step; until then, refuse what we can't show instead of failing silently.
        navigationResponse.canShowMIMEType ? .allow : .cancel
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        findIcon()
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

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
        guard let onOpenNewPage else { return nil }
        let page = PageController(configuration: configuration)
        onOpenNewPage(page, false)
        return page.webView
    }

    public func webViewDidClose(_ webView: WKWebView) {
        webView.window?.performClose(nil)
    }

    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host
        alert.informativeText = message
        _ = await present(alert, in: webView)
    }

    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return await present(alert, in: webView) == .alertFirstButtonReturn
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        let response: NSApplication.ModalResponse
        if let window = webView.window {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = panel.runModal()
        }
        return response == .OK ? panel.urls : nil
    }

    private func present(_ alert: NSAlert, in webView: WKWebView) async -> NSApplication.ModalResponse {
        if let window = webView.window {
            return await alert.beginSheetModal(for: window)
        }
        return alert.runModal()
    }
}
