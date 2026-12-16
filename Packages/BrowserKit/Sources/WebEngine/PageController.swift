import AppKit
import BrowserCore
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
    /// Everything on the page came over HTTPS.
    public var hasOnlySecureContent = false
    /// The last load was refused because of the site's certificate.
    public var certificateProblem: CertificateProblem?
    /// The address that was refused, when `certificateProblem` is set.
    public var certificateProblemURL: URL?

    /// How safe the connection is, for the lock in the address pill.
    public var security: ConnectionSecurity {
        ConnectionSecurity.evaluate(url: certificateProblemURL ?? url, hasOnlySecureContent: hasOnlySecureContent, certificateProblem: certificateProblem)
    }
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
    /// The page started a download (a link with `download`, an attachment, a file it can't show).
    public var onDownload: ((WKDownload) -> Void)?

    private var observations: [NSKeyValueObservation] = []
    private var iconURL: URL?
    /// Set by the security extension when a load is refused for its certificate.
    var certificateFailure: (problem: CertificateProblem, url: URL?, trust: SecTrust?)? {
        didSet { refreshState() }
    }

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
        certificateFailure = nil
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
    // MARK: Agents

    /// Agents' scripts run here, apart from the page and from features.
    static let agentWorld = WKContentWorld.world(name: "koru-agent")

    /// A tab that was never shown has no size, so nothing on it has a place to click.
    /// Gives it the size of the window's page area before an agent works on it.
    public func ensureViewport(_ size: CGSize) {
        guard webView.superview == nil, webView.frame.width < 100 || webView.frame.height < 100 else { return }
        let fallback = CGSize(width: 1280, height: 800)
        let usable = size.width >= 320 && size.height >= 240 ? size : fallback
        webView.frame = CGRect(origin: .zero, size: usable)
    }

    /// Runs `PageAction.script` with its input and returns the JSON string it answers.
    /// Gives up after `timeout`, so a page that never answers can't hold an agent forever.
    public func runAgentScript(_ script: String, input: String, timeout: Duration = .seconds(15)) async throws -> String {
        let once = Once<String>(timeout: timeout, AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
            once.start(continuation)
            webView.callAsyncJavaScript(script, arguments: ["input": input], in: nil, in: Self.agentWorld) { result in
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let value): once.finish(.success(value as? String ?? ""))
                    case .failure(let error): once.finish(.failure(error))
                    }
                }
            }
        }
    }

    public struct Screenshot: Sendable {
        public var data: Data
        public var width: Int
        public var height: Int
    }

    /// A JPEG of what the tab shows, at most `maxWidth` points wide, at 1x so it stays small.
    /// Works for tabs in the background: a tab that isn't on screen is lent a window that is
    /// never shown, just for the picture.
    public func screenshotJPEG(maxWidth: CGFloat = 1280, quality: Double = 0.75) async throws -> Screenshot {
        let configuration = WKSnapshotConfiguration()
        if webView.bounds.width > maxWidth { configuration.snapshotWidth = NSNumber(value: Double(maxWidth)) }
        var lent: (window: NSWindow, frame: CGRect)?
        if webView.window == nil {
            let frame = webView.frame
            let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: frame.width, height: frame.height),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isExcludedFromWindowsMenu = true
            window.ignoresMouseEvents = true
            window.contentView?.addSubview(webView)
            webView.frame = window.contentView?.bounds ?? frame
            lent = (window, frame)
            try? await Task.sleep(for: .milliseconds(200))
        }
        defer {
            if let lent {
                webView.removeFromSuperview()
                webView.frame = lent.frame
                lent.window.close()
            }
        }
        let once = Once<Screenshot>(timeout: .seconds(10), AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Screenshot, any Error>) in
            once.start(continuation)
            webView.takeSnapshot(with: configuration) { image, error in
                MainActor.assumeIsolated {
                    if let image, let shot = Self.jpeg(image, quality: quality) {
                        once.finish(.success(shot))
                    } else {
                        once.finish(.failure(error ?? AgentError.emptyPage))
                    }
                }
            }
        }
    }

    private static func jpeg(_ image: NSImage, quality: Double) -> Screenshot? {
        let width = Int(image.size.width.rounded()), height = Int(image.size.height.rounded())
        guard width > 0, height > 0, let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: image.size).fill()
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: quality]) else { return nil }
        return Screenshot(data: data, width: width, height: height)
    }

    public enum AgentError: Error, LocalizedError {
        case emptyPage, timedOut
        public var errorDescription: String? {
            switch self {
            case .emptyPage: "The page has nothing to show yet. Try again once it loads."
            case .timedOut: "The page didn't answer in time. It may be busy; try again."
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
            webView.observe(\.hasOnlySecureContent) { _, _ in MainActor.assumeIsolated(refresh) },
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
            iconURL: iconURL,
            hasOnlySecureContent: webView.hasOnlySecureContent,
            certificateProblem: certificateFailure?.problem,
            certificateProblemURL: certificateFailure?.url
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
        // A new page clears the warning, but not a page shown in place of the refused one.
        if navigationAction.targetFrame?.isMainFrame == true, navigationAction.request.url != certificateFailure?.url {
            certificateFailure = nil
        }
        // ⌘-click opens a background tab, ⌘⇧-click a foreground one, like Safari.
        if navigationAction.navigationType == .linkActivated, navigationAction.modifierFlags.contains(.command) {
            openInNewPage(navigationAction.request, inBackground: !navigationAction.modifierFlags.contains(.shift))
            return .cancel
        }
        if navigationAction.shouldPerformDownload { return onDownload == nil ? .cancel : .download }
        return .allow
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let attachment = (navigationResponse.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        guard attachment || !navigationResponse.canShowMIMEType else { return .allow }
        // Only the page itself downloads; a hidden frame can't drop files on you.
        return navigationResponse.isForMainFrame && onDownload != nil ? .download : .cancel
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        onDownload?(download)
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        onDownload?(download)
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

/// Resumes a continuation once: with the answer, or with an error when time runs out.
@MainActor
private final class Once<T: Sendable> {
    private var continuation: CheckedContinuation<T, any Error>?
    private let timeout: Duration
    private let timeoutError: any Error

    init(timeout: Duration, _ timeoutError: any Error) {
        self.timeout = timeout
        self.timeoutError = timeoutError
    }

    func start(_ continuation: CheckedContinuation<T, any Error>) {
        self.continuation = continuation
        Task { @MainActor [weak self, timeout] in
            try? await Task.sleep(for: timeout)
            guard let self else { return }
            self.finish(.failure(self.timeoutError))
        }
    }

    func finish(_ result: Result<T, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}
