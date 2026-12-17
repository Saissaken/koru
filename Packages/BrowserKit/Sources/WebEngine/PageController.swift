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
    /// The page on screen came over a certificate you accepted with Visit Anyway.
    public var certificateBypassed = false

    /// How safe the connection is, for the lock in the address pill.
    public var security: ConnectionSecurity {
        ConnectionSecurity.evaluate(url: certificateProblemURL ?? url, hasOnlySecureContent: hasOnlySecureContent,
                                    certificateProblem: certificateProblem, certificateBypassed: certificateBypassed)
    }
    /// Set while Koru shows its own error page instead of the page: `PageFailure.identifier`.
    public var failure: String?
    /// The page is playing something you can hear (muted videos don't count).
    public var isPlayingSound = false
    /// The tab was muted: whatever it plays, you don't hear it.
    public var isMuted = false
    /// The page's `theme-color`, if it names one.
    public var themeColor: PageColor?
}

/// Owns one WKWebView: one tab. Knows nothing about tabs or windows.
@MainActor
public final class PageController: NSObject {
    public let webView: WKWebView
    public private(set) var state = PageState()

    /// Called whenever `state` changes.
    public var onStateChange: ((PageState) -> Void)?
    /// The web process of a page that isn't on screen ended. The owner puts the tab to sleep.
    public var onBackgroundTermination: (() -> Void)?
    /// A page asked for a new tab (⌘-click, target=_blank, window.open).

    /// The handler must adopt the given controller as a new tab.
    public var onOpenNewPage: ((PageController, _ inBackground: Bool) -> Void)?
    /// The page asked for the camera, the microphone or your location. Answers whether to allow it.
    /// Without a handler everything is refused.
    public var onPermissionRequest: ((PermissionRequest) async -> Bool)?
    /// The site's choice for what Koru never prompts for: screen sharing, pop-ups, autoplay, JavaScript,
    /// clean links.
    /// Without a handler every site follows the default.
    public var siteDecision: ((SitePermission, _ site: String) -> PermissionDecision)?
    /// An http:// load sent over HTTPS, until the answer arrives; see `HTTPSUpgrade`.
    private var pendingUpgrade: (original: URL, secure: URL)?
    /// WebKit's privacy policy given to the last main-frame load; see `hasFingerprintingProtection`.
    var lastPrivacyPolicy: UInt?
    /// The page started a download (a link with `download`, an attachment, a file it can't show).
    public var onDownload: ((WKDownload) -> Void)?
    /// The page closed itself (`window.close()` in a popup). The owner closes its tab.
    public var onClose: (() -> Void)?
    /// Asked before a clicked link opens. Returning true means the browser opened it somewhere
    /// else, like another profile, and this page cancels it.
    public var opensLinkElsewhere: ((URL) -> Bool)?
    /// A page finished loading without an error, for search by meaning.
    public var onLoadFinished: (() -> Void)?

    private var observations: [NSKeyValueObservation] = []
    private var iconURL: URL?
    /// Set by the security extension when a load is refused for its certificate.
    var certificateFailure: (problem: CertificateProblem, url: URL?, trust: SecTrust?)? {
        didSet { refreshState() }
    }
    /// What the error page on screen stands for, so Reload tries the real address again.
    private var failure: (kind: PageFailure, url: URL?)?
    private var errorNavigation: WKNavigation?
    /// The page on screen came over a certificate accepted with Visit Anyway. Set when it commits.
    var certificateBypassed = false
    /// What the error page on screen offers besides Try Again; a click runs nothing else.
    var errorActions: [ErrorPageAction] = []
    /// A secondary button of Koru's error page was clicked. The owner runs its command.
    public var onErrorAction: ((ErrorPageAction) -> Void)?
    /// The page's own HTTP status, also for `page.network`.
    private(set) var mainFrameStatus: Int?
    /// A new page was allowed and hasn't arrived yet. Until it does, the old page stays on screen
    /// and so does its address: otherwise a page could show bank.com in the address bar by
    /// starting a load to it that never finishes.
    private var loadIsPending = false
    private var committedURL: URL?
    /// The address Koru itself asked for last (typed, a command), until it commits.
    private var koruLoad: URL?
    /// One "Open in another app?" question at a time.
    private var isAskingToOpenApp = false
    /// Dialogs and downloads the page started by itself; see `PageInterruptions`.
    var interruptions = PageInterruptions()
    /// One "download several files?" question at a time; other downloads wait for its answer.
    private var downloadQuestion: Task<Bool, Never>?
    /// The main-frame navigation allowed last was Koru's own load.
    private var lastAllowedWasKoru = false
    /// Counts main-frame navigations allowed, and which count each provisional load started under,
    /// so an older load that gives way to a newer one can't end the wait for the newer one.
    private var allowedLoads = 0
    private var provisionalLoads: [ObjectIdentifier: Int] = [:]
    private var crashes = CrashPolicy()
    /// Times this page's web content process ended, for the top-site sweep's report.
    public private(set) var webProcessTerminations = 0
    /// The page's frames that agents' tools can reach, numbered from 1 as they appear (0 is the page itself).
    var agentFrames: [AgentFrame] = []
    var nextAgentFrame = 1
    /// The `alert`, `confirm` or `prompt` the page waits on for an agent's answer; see
    /// PageController+Dialogs.swift.
    public internal(set) var agentDialog: AgentDialog?
    var agentDialogAnswer: CheckedContinuation<AgentDialogAnswer, Never>?
    var agentDialogNumber = 0
    /// Agents' scripts running now, by key. A dialog stops them: the page can't answer until it's gone.
    var stopAgentScripts: [UUID: @MainActor (any Error) -> Void] = [:]
    /// The page tried to open a pop-up and got none (no click just before, or the site is set to
    /// Block). See PageController+PopUps.swift.
    public var onPopUpBlocked: ((URL) -> Void)?
    /// The page asked for a passkey or security key and it failed. See PageController+Passkeys.swift.
    public var onPasskeyFailure: (() -> Void)?
    /// When this page last got a new window, so a `noopener` window isn't taken for a blocked one.
    var lastOpenedWindow: Date?
    /// The pointer moved onto a link (its address) or off every link (nil). See PageController+Signals.swift.
    public var onLinkHover: ((URL?) -> Void)?
    /// A search sent with the page's own search box, so ⌘T can learn the site's search.
    public var onSearchSubmit: ((SearchFormSubmission) -> Void)?
    /// A page on screen reloaded by itself because its web process ended, so the UI can say why.
    public var onReloadAfterCrash: (() -> Void)?
    /// Whether the page makes sound, and the frame that played last, so Play can resume it there.
    var playingSound = false { didSet { if playingSound != oldValue { refreshState() } } }
    var soundFrame: WKFrameInfo?
    /// Set by `setMuted(_:)`, in PageController+Signals.swift.
    var muted = false { didSet { if muted != oldValue { refreshState() } } }
    /// A user agent that wins over the site's, while responsive design mode shows an iPhone. nil: the usual one.
    public var userAgentOverride: String? {
        didSet {
            guard userAgentOverride != oldValue else { return }
            webView.customUserAgent = userAgentOverride ?? WebEngine.customUserAgent(for: webView.url)
            if webView.url != nil { webView.reload() }
        }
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
        AgentFrameListener.shared.pages.setObject(self, forKey: webView)
        UserInputTracker.start()
    }

    public func load(_ url: URL) {
        // A page that waits for an agent's answer can't leave; going elsewhere answers Cancel.
        answerAgentDialog(.dismiss)
        certificateFailure = nil
        koruLoad = url
        pendingUpgrade = nil
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else if WebEngine.upgradesToHTTPS, let secure = HTTPSUpgrade.upgraded(url, skipping: fallbackHosts) {
            // HTTPS first, only for loads Koru starts; handleLoadFailure falls back to HTTP.
            pendingUpgrade = (original: url, secure: secure)
            koruLoad = secure
            webView.load(URLRequest(url: secure))
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    /// Sites found without HTTPS, kept apart for private windows so they leave nothing behind.
    private var fallbackHosts: Set<String> {
        get { webView.configuration.websiteDataStore.isPersistent ? WebEngine.httpFallbackHosts : WebEngine.privateHTTPFallbackHosts }
        set {
            if webView.configuration.websiteDataStore.isPersistent {
                WebEngine.httpFallbackHosts = newValue
            } else {
                WebEngine.privateHTTPFallbackHosts = newValue
            }
        }
    }

    /// `site.continueOverHTTP`: the site has no HTTPS, so its HTTP address loads, and stays HTTP
    /// for this site until Koru quits. Only from the page that said so.
    public func continueOverHTTP() throws {
        guard let failure, failure.kind == .httpsUnavailable, let url = failure.url,
              url.scheme?.lowercased() == "http", let host = url.host?.lowercased(), !host.isEmpty else {
            throw CommandError.unavailable("This page isn't asking to continue over HTTP.")
        }
        fallbackHosts.insert(host)
        load(url)
    }

    /// Reloads the page. On an error page, tries the address that failed.
    public func reload() {
        answerAgentDialog(.dismiss)
        if let failure, let url = failure.url {
            load(url)
        } else if webView.url == nil, let url = state.url {
            load(url)
        } else {
            webView.reload()
        }
    }

    // MARK: History

    /// The tab's back and forward history, as WebKit saves it. nil before anything loaded.
    public var sessionState: Data? {
        guard webView.backForwardList.currentItem != nil else { return nil }
        return webView.interactionState as? Data
    }

    /// Restores history saved by `sessionState`, which also loads its current page.
    /// Loads `fallback` instead when WebKit can't read it.
    public func restore(_ sessionState: Data, fallback url: URL?) {
        // Koru brings the tab back itself, so its address may show before the page arrives.
        koruLoad = url
        webView.interactionState = sessionState
        if webView.backForwardList.currentItem == nil, let url { load(url) }
    }

    // MARK: Errors

    /// Shows Koru's own page for a failure, keeping the failed address in the address bar.
    public func showError(_ kind: PageFailure, for url: URL?) {
        let text = Self.text(for: kind)
        errorActions = kind.actions(for: url, canGoBack: errorPageCanGoBack(for: url), hasCertificate: serverTrust != nil,
                                    canVisitAnyway: offersVisitAnyway)
        let buttons = errorActions.map { ErrorPageButton($0, title: Self.buttonTitle(for: $0)) }
        let html = ErrorPage.html(text, url: url, symbol: kind.symbol, retriesWhenOnline: kind.retriesWhenOnline, buttons: buttons)
        failure = (kind, url)
        guard let pageURL = url ?? URL(string: "about:blank"),
              let response = HTTPURLResponse(url: pageURL, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "text/html; charset=utf-8"]) else { return }
        errorNavigation = webView.loadSimulatedRequest(URLRequest(url: pageURL), response: response, responseData: Data(html.utf8))
        refreshState()
    }

    /// A button of the error page on screen was clicked: runs it only if that page offered it.
    func errorActionClicked(_ identifier: String) {
        guard failure != nil, errorNavigation == nil,
              let action = errorActions.first(where: { $0.identifier == identifier }) else { return }
        onErrorAction?(action)
    }

    /// A load failed. Before anything showed, Koru shows why; a page already on screen stays as it is.
    private func handleLoadFailure(_ error: any Error, afterCommit: Bool) {
        if !afterCommit { noteCertificateFailure(error) }
        let error = error as NSError
        guard !afterCommit else { return }
        if let upgrade = pendingUpgrade {
            pendingUpgrade = nil
            let failing = (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)?.host?.lowercased()
            if error.domain == NSURLErrorDomain, HTTPSUpgrade.fallsBack(afterErrorCode: error.code),
               failing == nil || failing == upgrade.secure.host?.lowercased(),
               upgrade.original.host?.isEmpty == false {
                // No secure connection: ask before loading it over HTTP (`continueOverHTTP`).
                showError(.httpsUnavailable, for: upgrade.original)
                return
            }
        }
        guard let kind = PageFailure(domain: error.domain, code: error.code) else { return }
        let url = (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
            ?? (error.userInfo[NSURLErrorFailingURLStringErrorKey] as? String).flatMap(URL.init(string:))
            ?? webView.url
        showError(kind, for: url)
    }

    /// The server sent an error status. If the page it sent is empty, show why instead of a blank tab.
    private func checkForEmptyErrorPage(status: Int) {
        let script = """
        (() => {
          const body = document.body;
          if (!body) return true;
          if (body.innerText.trim().length > 0) return false;
          return !document.querySelector('img, video, canvas, iframe, svg, object, embed');
        })()
        """
        let url = webView.url
        webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, case .success(let value) = result, value as? Bool == true, self.webView.url == url else { return }
                self.showError(.httpStatus(status), for: url)
            }
        }
    }

    private static func text(for kind: PageFailure) -> ErrorPageText {
        let retry = String(localized: "Try Again")
        switch kind {
        case .offline:
            return ErrorPageText(title: String(localized: "You're Offline"),
                                 message: String(localized: "Your Mac isn't connected to the internet. Koru will try again when it's back online."),
                                 retry: retry)
        case .hostNotFound:
            return ErrorPageText(title: String(localized: "Can't Find This Site"),
                                 message: String(localized: "The address may be misspelled, or the site may no longer exist."),
                                 retry: retry)
        case .cannotConnect:
            return ErrorPageText(title: String(localized: "Can't Connect to This Site"),
                                 message: String(localized: "The site isn't answering. It may be down, or a firewall may be blocking it."),
                                 retry: retry)
        case .timedOut:
            return ErrorPageText(title: String(localized: "The Site Took Too Long"),
                                 message: String(localized: "The site didn't answer in time. It may be busy; try again in a moment."),
                                 retry: retry)
        case .insecureConnection:
            return ErrorPageText(title: String(localized: "This Connection Isn't Private"),
                                 message: String(localized: "The site's certificate isn't valid, so someone could read or change what you send. Koru stopped loading it."),
                                 retry: retry)
        case .httpsUnavailable:
            return ErrorPageText(title: String(localized: "This Site Doesn't Offer a Secure Connection"),
                                 message: String(localized: "Koru tried HTTPS first, but the site doesn't support it. Over HTTP, anyone on your network could read or change what you see and send."),
                                 retry: retry)
        case .badAddress:
            return ErrorPageText(title: String(localized: "Koru Can't Open This Address"),
                                 message: String(localized: "The address isn't valid, or it points to something Koru can't show."),
                                 retry: retry)
        case .tooManyRedirects:
            return ErrorPageText(title: String(localized: "This Page Keeps Redirecting"),
                                 message: String(localized: "The site sends Koru in a loop. Clearing the site's cookies may fix it."),
                                 retry: retry)
        case .httpStatus(let status):
            return ErrorPageText(title: String(localized: "The Site Answered with an Error"),
                                 message: String(localized: "The server sent error \(status) and nothing to show. The page may have moved, or the site may be having trouble."),
                                 retry: retry)
        case .crashed:
            return ErrorPageText(title: String(localized: "This Page Stopped Working"),
                                 message: String(localized: "It closed unexpectedly more than once, so Koru stopped reloading it. The rest of Koru is fine."),
                                 retry: String(localized: "Reload"))
        case .other(let code):
            return ErrorPageText(title: String(localized: "Koru Can't Open This Page"),
                                 message: String(localized: "Something went wrong while loading it (error \(code))."),
                                 retry: retry)
        }
    }

    /// Runs a script in the page's own world, or another one, and returns its result as text. For page features
    /// like notifications, which must talk to the page's scripts, and for tests.
    /// - Parameter timeout: how long to wait for a page that may be stuck; no answer in time is nil.
    public func pageValue(_ script: String, arguments: [String: String] = [:], in world: WKContentWorld = .page, timeout: Duration? = nil) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let answer = PageAnswer<String?>(continuation)
            webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: world) { result in
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let value): answer.give(value is NSNull ? nil : "\(value)")
                    case .failure: answer.give(nil)
                    }
                }
            }
            if let timeout {
                Task { @MainActor in
                    try? await Task.sleep(for: timeout)
                    answer.give(nil)
                }
            }
        }
    }

    /// Stops the camera or microphone right away, after the site lost the permission.
    public func stopCapture(_ permission: SitePermission) {
        switch permission {
        case .camera: webView.setCameraCaptureState(.none, completionHandler: nil)
        case .microphone: webView.setMicrophoneCaptureState(.none, completionHandler: nil)
        case .location, .notifications, .screenSharing, .popups, .autoplay, .javascript, .cleanLinks: break
        }
    }

    /// What agents read of the page and its visible frames: the text (`page.read`) or an outline
    /// with refs (`page.snapshot`), without what a person can't see. Runs in the agents' script
    /// world, so the page can't intercept it.
    public func agentContent(_ kind: PageReadKind) async -> String {
        let answers = await everyFrame(kind.input())
        return String(PageFrames.content(kind, answers: answers).prefix(PageReadRange.collectLimit))
    }

    /// Search by meaning reads pages here, apart from the page, features and agents.
    static let indexWorld = WKContentWorld.world(name: "koru-index")

    /// The page's description and the start of its main text, for search by meaning
    /// (`SemanticText.captureScript`). Nil on pages with a password field or when the script fails.
    public func indexableContent() async -> (description: String, text: String)? {
        await withCheckedContinuation { (continuation: CheckedContinuation<(description: String, text: String)?, Never>) in
            webView.callAsyncJavaScript(SemanticText.captureScript, arguments: [:], in: nil, in: Self.indexWorld) { result in
                MainActor.assumeIsolated {
                    guard case .success(let value) = result, let answer = value as? [String: Any] else {
                        continuation.resume(returning: nil)
                        return
                    }
                    continuation.resume(returning: (answer["description"] as? String ?? "", answer["text"] as? String ?? ""))
                }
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

    /// Runs `PageAction.script` with its input, in the page or in one of its frames, and returns
    /// the JSON string it answers. Gives up after `timeout`, so a page that never answers can't
    /// hold an agent forever.
    public func runAgentScript(_ script: String, input: String, in frame: WKFrameInfo? = nil, timeout: Duration = .seconds(15)) async throws -> String {
        // The page's scripts wait for its dialog; nothing would answer until the agent does.
        if let agentDialog { throw CommandError.unavailable(agentDialog.blockingReason) }
        let once = Once<String>(timeout: timeout, AgentError.timedOut)
        let key = UUID()
        stopAgentScripts[key] = { once.finish(.failure($0)) }
        defer { stopAgentScripts[key] = nil }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
            once.start(continuation)
            webView.callAsyncJavaScript(script, arguments: ["input": input], in: frame, in: Self.agentWorld) { result in
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let value): once.finish(.success(value as? String ?? ""))
                    case .failure(let error): once.finish(.failure(error))
                    }
                }
            }
        }
    }

    /// Runs a feature's function body in its own content world. Answers the result when it's a string.
    public func runScript(_ functionBody: String, in world: WKContentWorld, timeout: Duration = .seconds(15)) async throws -> String? {
        let once = Once<String?>(timeout: timeout, AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String?, any Error>) in
            once.start(continuation)
            webView.callAsyncJavaScript(functionBody, arguments: [:], in: nil, in: world) { result in
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let value): once.finish(.success(value as? String))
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

    struct LentWindow {
        let window: NSWindow
        let frame: CGRect
    }

    /// The window lent to a tab that isn't on screen. Nobody sees it, so nothing may wait in it
    /// for a person: no dialog, no sheet.
    final class BorrowedWindow: NSWindow {}

    /// Whether a person can see the page: it is in one of Koru's windows, not a borrowed one.
    var isOnScreen: Bool {
        guard let window = webView.window else { return false }
        return !(window is BorrowedWindow)
    }

    /// A tab that isn't on screen has no window. Lends it one that is never shown, so it can draw
    /// and take events. Nil when the tab has a window of its own.
    func lendWindow() -> LentWindow? {
        guard webView.window == nil else { return nil }
        let frame = webView.frame
        let window = BorrowedWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: frame.width, height: frame.height),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.ignoresMouseEvents = true
        window.contentView?.addSubview(webView)
        webView.frame = window.contentView?.bounds ?? frame
        return LentWindow(window: window, frame: frame)
    }

    /// Takes the lent window back, unless the tab was put on screen meanwhile.
    func giveBack(_ lent: LentWindow?) {
        guard let lent else { return }
        if webView.window === lent.window {
            webView.removeFromSuperview()
            webView.frame = lent.frame
        }
        lent.window.close()
    }

    /// A JPEG of what the tab shows, at most `maxWidth` points wide, at 1x so it stays small.
    /// Works for tabs in the background: a tab that isn't on screen is lent a window that is
    /// never shown, just for the picture.
    public func screenshotJPEG(maxWidth: CGFloat = 1280, quality: Double = 0.75) async throws -> Screenshot {
        // WebKit doesn't draw a page that waits for a dialog; say why instead of timing out.
        if let agentDialog { throw CommandError.unavailable(agentDialog.blockingReason) }
        let configuration = WKSnapshotConfiguration()
        if webView.bounds.width > maxWidth { configuration.snapshotWidth = NSNumber(value: Double(maxWidth)) }
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        // A view that isn't on screen may never get the screen update a snapshot waits for, so the
        // first try can time out. Then take what WebKit already drew instead of waiting.
        do {
            return try await snapshot(configuration, quality: quality, timeout: .seconds(5))
        } catch AgentError.timedOut {
            configuration.afterScreenUpdates = false
            return try await snapshot(configuration, quality: quality, timeout: .seconds(5))
        }
    }

    private func snapshot(_ configuration: WKSnapshotConfiguration, quality: Double, timeout: Duration) async throws -> Screenshot {
        let once = Once<Screenshot>(timeout: timeout, AgentError.timedOut)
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

    /// `lendWindow()`, then a moment for WebKit to draw in the lent window.
    private func lendWindowIfNeeded() async -> LentWindow? {
        let lent = lendWindow()
        if lent != nil { try? await Task.sleep(for: .milliseconds(200)) }
        return lent
    }

    // MARK: Screenshots to the clipboard

    /// The box of an element, found by `ScreenshotElement.script` with the given input.
    public func elementBox(input: String) async throws -> ScreenshotElement.Box {
        try ScreenshotElement.box(from: try await runAgentScript(ScreenshotElement.script, input: input, timeout: .seconds(5)))
    }

    /// A PNG of part of what the tab shows, at the screen's resolution. `rect` is in points of the
    /// web view, top left origin; nil means everything on screen.
    public func snapshotPNG(of rect: CGRect? = nil) async throws -> Screenshot {
        let configuration = WKSnapshotConfiguration()
        if let rect { configuration.rect = rect }
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        // As in `screenshotJPEG`: a view that isn't on screen may never get the update a snapshot
        // waits for, so after a short wait take what WebKit already drew.
        do {
            return try await snapshotPNG(configuration, timeout: .seconds(3))
        } catch AgentError.timedOut {
            configuration.afterScreenUpdates = false
            return try await snapshotPNG(configuration, timeout: .seconds(5))
        }
    }

    private func snapshotPNG(_ configuration: WKSnapshotConfiguration, timeout: Duration) async throws -> Screenshot {
        let once = Once<Screenshot>(timeout: timeout, AgentError.timedOut)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Screenshot, any Error>) in
            once.start(continuation)
            webView.takeSnapshot(with: configuration) { image, error in
                MainActor.assumeIsolated {
                    if let image, let shot = Self.png(image) {
                        once.finish(.success(shot))
                    } else {
                        once.finish(.failure(error ?? AgentError.emptyPage))
                    }
                }
            }
        }
    }

    /// A PNG of the whole scrolling page. WebKit makes a PDF of the full page, as it looks on
    /// screen, which is then drawn into a bitmap at the screen's scale (less for very long pages).
    public func fullPagePNG() async throws -> Screenshot {
        let scale = Double(webView.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        let lent = await lendWindowIfNeeded()
        defer { giveBack(lent) }
        let once = Once<Data>(timeout: .seconds(30), AgentError.timedOut)
        let pdf = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
            once.start(continuation)
            webView.createPDF(configuration: WKPDFConfiguration()) { result in
                MainActor.assumeIsolated { once.finish(result) }
            }
        }
        guard let shot = Self.png(fromPDF: pdf, preferredScale: scale) else { throw AgentError.emptyPage }
        return shot
    }

    private static func png(_ image: NSImage) -> Screenshot? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = rep.representation(using: .png, properties: [:]) else { return nil }
        return Screenshot(data: data, width: cgImage.width, height: cgImage.height)
    }

    /// Draws every page of a PDF, top to bottom, into one PNG.
    private static func png(fromPDF data: Data, preferredScale: Double) -> Screenshot? {
        guard let pdf = NSPDFImageRep(data: data), pdf.pageCount > 0 else { return nil }
        var sizes: [CGSize] = []
        for index in 0..<pdf.pageCount {
            pdf.currentPage = index
            sizes.append(pdf.bounds.size)
        }
        let width = sizes.map(\.width).max() ?? 0
        let height = sizes.reduce(0) { $0 + $1.height }
        guard width >= 1, height >= 1 else { return nil }
        let scale = ScreenshotGeometry.renderScale(width: Double(width), height: Double(height), preferred: preferredScale)
        let pixelsWide = Int((Double(width) * scale).rounded(.up)), pixelsHigh = Int((Double(height) * scale).rounded(.up))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixelsWide, pixelsHigh: pixelsHigh, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: width, height: height)
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        // The bitmap's origin is at the bottom: the first page goes at the top.
        var top = height
        for (index, size) in sizes.enumerated() {
            pdf.currentPage = index
            top -= size.height
            pdf.draw(in: NSRect(x: 0, y: top, width: size.width, height: size.height))
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return Screenshot(data: png, width: pixelsWide, height: pixelsHigh)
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
        case emptyPage, timedOut, frameGone
        public var errorDescription: String? {
            switch self {
            case .emptyPage: "The page has nothing to show yet. Try again once it loads."
            case .timedOut: "The page didn't answer in time. It may be busy; try again."
            case .frameGone: "That frame is gone; the page changed. Run page_find again."
            }
        }
    }

    /// Opens the Web Inspector. WebKit offers it only through its inspector object, which isn't
    /// public on macOS; the context menu's "Inspect Element" is the fallback.
    public func showInspector() throws { try inspector(perform: "show") }

    /// Opens the Web Inspector at its console.
    public func showConsole() throws { try inspector(perform: "showConsole") }

    private func inspector(perform action: String) throws {
        let inspectorSelector = NSSelectorFromString("_inspector")
        guard webView.responds(to: inspectorSelector),
              let inspector = webView.perform(inspectorSelector)?.takeUnretainedValue() as? NSObject else {
            throw InspectorError.unavailable
        }
        let selector = NSSelectorFromString(action)
        if inspector.responds(to: selector) {
            inspector.perform(selector)
        } else if inspector.responds(to: NSSelectorFromString("show")) {
            inspector.perform(NSSelectorFromString("show"))
        } else {
            throw InspectorError.unavailable
        }
    }

    public enum InspectorError: Error, LocalizedError {
        case unavailable
        public var errorDescription: String? { "Right-click the page and choose Inspect Element." }
    }

    public func goBack() { answerAgentDialog(.dismiss); webView.goBack() }
    public func goForward() { answerAgentDialog(.dismiss); webView.goForward() }
    /// Also when the tab closes or sleeps: a dialog that waits for an agent gets Cancel.
    public func stopLoading() { answerAgentDialog(.dismiss); webView.stopLoading() }

    /// How big the page shows: 1 is 100%. Koru keeps it per site (`SiteZoomStore`).
    public var zoom: Double {
        get { Double(webView.pageZoom) }
        set {
            let level = SiteZoomStore.clamped(newValue)
            if abs(Double(webView.pageZoom) - level) > 0.001 { webView.pageZoom = CGFloat(level) }
        }
    }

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
            webView.observe(\.themeColor) { _, _ in MainActor.assumeIsolated(refresh) },
        ]
    }

    /// An AppKit color as sRGB components; nil for patterns and other colors without them.
    static func pageColor(_ color: NSColor) -> PageColor? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return PageColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent, alpha: rgb.alphaComponent)
    }

    private func refreshState() {
        // While a new page hasn't arrived, the address stays the one on screen. A tab with nothing
        // on screen yet (a popup) shows only an address Koru asked for itself, never the one a page
        // asked for: its opener can write into the blank popup while that load hangs.
        if !loadIsPending { committedURL = webView.url }
        let next = PageState(
            url: loadIsPending ? (committedURL ?? koruLoad) : webView.url,
            title: webView.title ?? "",
            isLoading: webView.isLoading,
            progress: webView.estimatedProgress,
            canGoBack: webView.canGoBack,
            canGoForward: webView.canGoForward,
            iconURL: iconURL,
            hasOnlySecureContent: webView.hasOnlySecureContent,
            certificateProblem: certificateFailure?.problem,
            certificateProblemURL: certificateFailure?.url,
            certificateBypassed: certificateBypassed,
            failure: failure?.kind.identifier,
            isPlayingSound: playingSound,
            isMuted: muted,
            themeColor: webView.themeColor.flatMap(Self.pageColor)
        )
        guard next != state else { return }
        state = next
        onStateChange?(next)
    }

    /// How long the questions asked before a tab sleeps wait: a stuck page, the kind you'd most
    /// want asleep, never answers, and counts as idle with nothing to keep.
    static let sleepQuestionTimeout: Duration = .seconds(2)

    /// Whether the page is doing something you'd notice if it went to sleep.
    public func isBusy() async -> Bool {
        if webView.cameraCaptureState == .active || webView.microphoneCaptureState == .active { return true }
        if await isPlayingMedia(timeout: Self.sleepQuestionTimeout) { return true }
        return await hasUnsavedInput()
    }

    /// A field holds text you typed and haven't sent; sleeping would lose it.
    public func hasUnsavedInput() async -> Bool {
        let value = await pageValue(HibernationGuards.unsavedInputScript, in: .defaultClient, timeout: Self.sleepQuestionTimeout)
        return value == "1" || value == "true"
    }

    /// The main frame's `sessionStorage`, to give back when the tab wakes.
    public func sessionStorageSnapshot() async -> SessionStorageSnapshot? {
        await pageValue(SessionStorageSnapshot.readScript, in: .defaultClient, timeout: Self.sleepQuestionTimeout).flatMap(SessionStorageSnapshot.parse)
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

/// Schemes WebKit shows itself. Anything else (mailto:, facetime:, zoommtg:...) belongs to another app.
private let webSchemes: Set<String> = ["http", "https", "file", "about", "blob", "data", "javascript"]

extension PageController: WKNavigationDelegate {
    /// Every load passes here. The page that loads gets its site's pop-up and autoplay rules, and
    /// fingerprinting protection when it's on.
    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences
    ) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        let policy = await navigationPolicy(for: navigationAction, in: webView)
        if policy == .allow, navigationAction.targetFrame?.isMainFrame ?? true {
            applySitePolicies(to: preferences, for: navigationAction.request.url)
            lastPrivacyPolicy = WebEngine.applyFingerprintingProtection(to: preferences)
        }
        return (policy, preferences)
    }

    private func navigationPolicy(for navigationAction: WKNavigationAction, in webView: WKWebView) async -> WKNavigationActionPolicy {
        // A new page clears the warning, but not a page shown in place of the refused one.
        if navigationAction.targetFrame?.isMainFrame == true, navigationAction.request.url != certificateFailure?.url {
            certificateFailure = nil
        }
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
        if navigationAction.shouldPerformDownload {
            guard onDownload != nil else { return .cancel }
            return await mayDownload(startedByKoru: navigationAction.request.url == koruLoad) ? .download : .cancel
        }
        guard navigationAction.targetFrame?.isMainFrame ?? true, let url = navigationAction.request.url else { return .allow }
        // Links to other apps open those apps, instead of an error. Only when the person clicked.
        if let scheme = url.scheme?.lowercased(), !webSchemes.contains(scheme) {
            if navigationAction.navigationType == .linkActivated { askToOpenApp(url) }
            return .cancel
        }
        // The upgraded address redirected back to HTTP: the site has no working HTTPS. Ask first,
        // as when it can't connect; Continue keeps the site on HTTP (`continueOverHTTP`).
        if let upgrade = pendingUpgrade, url.scheme?.lowercased() == "http",
           let host = url.host?.lowercased(), host == upgrade.original.host?.lowercased() {
            pendingUpgrade = nil
            Task { @MainActor [weak self] in self?.showError(.httpsUnavailable, for: url) }
            return .cancel
        }
        // Loading again as Koru only for Koru's own loads and same-site moves (NavigationReissue).
        let mayReissue = NavigationReissue.allowed(to: url, from: committedURL, startedByKoru: url == koruLoad)
        // Tracking parameters (fbclid, gclid, utm_...) come off before the page loads, unless the
        // site is set to keep them (`site.cleanLinks`).
        if mayReissue, (navigationAction.request.httpMethod ?? "GET") == "GET", navigationAction.navigationType != .backForward,
           let clean = LinkTracking.stripped(url, decision: { self.siteDecision?(.cleanLinks, $0) ?? .ask }) {
            var request = navigationAction.request
            request.url = clean
            if url == koruLoad { koruLoad = clean }
            webView.load(request)
            return .cancel
        }
        // Present as the browser chosen for this site. The user agent is part of the request,
        // so a fresh load restarts with the new one; moves in history keep their place.
        let agent = userAgentOverride ?? WebEngine.customUserAgent(for: url)
        if (webView.customUserAgent ?? "") != (agent ?? "") {
            webView.customUserAgent = agent
            let request = navigationAction.request
            if mayReissue, (request.httpMethod ?? "GET") == "GET", navigationAction.navigationType != .backForward,
               url.scheme?.lowercased().hasPrefix("http") == true {
                webView.load(request)
                return .cancel
            }
        }
        // A jump to a #section of the same page never commits, so it isn't waited for.
        if !Self.sameDocument(url, committedURL) {
            loadIsPending = true
            allowedLoads += 1
            lastAllowedWasKoru = url == koruLoad
            // Develop › Disable Caches: nothing cached is left for the new page to reuse.
            if WebEngine.cachesDisabled { await webView.configuration.websiteDataStore.removeData(ofTypes: WebEngine.cacheTypes, modifiedSince: .distantPast) }
        }
        return .allow
    }

    private static func sameDocument(_ url: URL, _ other: URL?) -> Bool {
        guard let other, url.fragment != nil else { return false }
        func withoutFragment(_ url: URL) -> String { url.absoluteString.components(separatedBy: "#")[0] }
        return withoutFragment(url) == withoutFragment(other)
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if navigationResponse.isForMainFrame {
            pendingUpgrade = nil
            mainFrameStatus = (navigationResponse.response as? HTTPURLResponse)?.statusCode
            noteStrictTransportSecurity(navigationResponse.response)
        }
        let attachment = (navigationResponse.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        guard attachment || !navigationResponse.canShowMIMEType else { return .allow }
        // Only the page itself downloads; a hidden frame can't drop files on you.
        guard navigationResponse.isForMainFrame, onDownload != nil else { return .cancel }
        return await mayDownload(startedByKoru: lastAllowedWasKoru) ? .download : .cancel
    }

    /// A page may start one download by itself; for more, the person on screen is asked once.
    /// Downloads Koru started (a typed address) never count.
    private func mayDownload(startedByKoru: Bool) async -> Bool {
        if startedByKoru { return true }
        if let downloadQuestion { return await downloadQuestion.value }
        switch interruptions.download(isOnScreen: webView.window != nil) {
        case .allow: return true
        case .refuse: return false
        case .ask: break
        }
        let site = committedURL.map(AddressDisplay.text(for:)) ?? String(localized: "This page")
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow “\(site)” to download several files?")
        alert.informativeText = String(localized: "The page started another download by itself. Allow it only if you expect several files from this site.")
        alert.addButton(withTitle: String(localized: "Allow"))
        alert.addButton(withTitle: String(localized: "Don't Allow"))
        let question = Task { @MainActor [weak self] () async -> Bool in
            guard let self else { return false }
            let allowed = await present(alert, in: webView) == .alertFirstButtonReturn
            interruptions.answerSeveralDownloads(allowed)
            downloadQuestion = nil
            return allowed
        }
        downloadQuestion = question
        return await question.value
    }

    public func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        await answer(challenge)
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        onDownload?(download)
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        onDownload?(download)
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let navigation { provisionalLoads[ObjectIdentifier(navigation)] = allowedLoads }
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // A new page: its frames will say hello again.
        agentFrames.removeAll()
        if let navigation { provisionalLoads[ObjectIdentifier(navigation)] = nil }
        loadIsPending = false
        interruptions.pageDidCommit(host: webView.url?.host, startedByKoru: koruLoad != nil)
        koruLoad = nil
        if navigation !== errorNavigation { certificateBypassed = pageUsesAcceptedCertificate() }
        refreshState()
        guard navigation !== errorNavigation else { return }
        if failure != nil {
            failure = nil
            errorActions = []
            refreshState()
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if navigation === errorNavigation {
            errorNavigation = nil
            attachErrorActions()
            return
        }
        findIcon()
        let succeeded = (mainFrameStatus ?? 200) < 400 && failure == nil
        if let status = mainFrameStatus, status >= 400 { checkForEmptyErrorPage(status: status) }
        mainFrameStatus = nil
        if succeeded { onLoadFinished?() }
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // A load that gave way to a newer one (a page starting a second load right after a first)
        // doesn't end the wait: otherwise the newer, still pending address would show.
        let startedUnder = navigation.flatMap { provisionalLoads.removeValue(forKey: ObjectIdentifier($0)) }
        if startedUnder == nil || startedUnder == allowedLoads { loadIsPending = false }
        handleLoadFailure(error, afterCommit: false)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        handleLoadFailure(error, afterCommit: true)
    }

    /// The page's web process ended (a crash, or macOS reclaiming memory). A tab that isn't on
    /// screen goes to sleep instead, and reloads when you open it. One on screen reloads, and
    /// `onReloadAfterCrash` lets a toast say why, unless it keeps crashing: then its error page
    /// says so. Reloading without a limit used to hammer heavy sites with requests until they
    /// rate-limited the browser.
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webProcessTerminations += 1
        if webView.window == nil, let onBackgroundTermination {
            onBackgroundTermination()
            return
        }
        let url = failure?.url ?? webView.url ?? state.url
        if crashes.shouldReload() {
            if failure != nil, let url { load(url) } else { webView.reload() }
            if webView.window != nil { onReloadAfterCrash?() }
        } else {
            showError(.crashed, for: url)
        }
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

    /// Asks before a page hands an address to another app (zoommtg:, vscode:, ssh:…), so a page
    /// can't launch apps or find out which ones are installed. Only the tab on screen asks.
    private func askToOpenApp(_ url: URL) {
        guard !isAskingToOpenApp, webView.window != nil,
              let app = NSWorkspace.shared.urlForApplication(toOpen: url) else { return }
        isAskingToOpenApp = true
        let name = FileManager.default.displayName(atPath: app.path)
        let site = committedURL?.host ?? String(localized: "This page")
        let alert = NSAlert()
        alert.messageText = String(localized: "Open “\(name)”?")
        alert.informativeText = String(localized: "\(site) wants to open a link in \(name).")
        alert.addButton(withTitle: String(localized: "Open"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        Task { @MainActor [weak self] in
            guard let self else { return }
            let answer = await present(alert, in: webView)
            isAskingToOpenApp = false
            if answer == .alertFirstButtonReturn { NSWorkspace.shared.open(url) }
        }
    }

    func present(_ alert: NSAlert, in webView: WKWebView) async -> NSApplication.ModalResponse {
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
