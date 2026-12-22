import AppKit
import BrowserCore
import WebKit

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
    var pendingUpgrade: (original: URL, secure: URL)?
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
    var failure: (kind: PageFailure, url: URL?)?
    var errorNavigation: WKNavigation?
    /// The page shown for `failure`, kept to show it again at a stand-in if its address is refused.
    var errorPageHTML = ""
    /// The `ErrorPageAddress` stand-in Koru is loading its error page at; no other load may go there.
    var errorPageStandIn: URL?
    /// The page on screen came over a certificate accepted with Visit Anyway. Set when it commits.
    var certificateBypassed = false
    /// What the error page on screen offers besides Try Again; a click runs nothing else.
    var errorActions: [ErrorPageAction] = []
    /// A secondary button of Koru's error page was clicked. The owner runs its command.
    public var onErrorAction: ((ErrorPageAction) -> Void)?
    /// The HTTP status of the page on its way in; cleared when it finishes loading.
    var mainFrameStatus: Int?
    /// The loaded page's own HTTP status, for `page.network`.
    var loadedPageStatus: Int?
    /// A new page was allowed and hasn't arrived yet. Until it does, the old page stays on screen
    /// and so does its address: otherwise a page could show bank.com in the address bar by
    /// starting a load to it that never finishes.
    var loadIsPending = false
    var committedURL: URL?
    /// The address Koru itself asked for last (typed, a command), until it commits.
    var koruLoad: URL?
    /// One "Open in another app?" question at a time.
    var isAskingToOpenApp = false
    /// Dialogs and downloads the page started by itself; see `PageInterruptions`.
    var interruptions = PageInterruptions()
    /// One "download several files?" question at a time; other downloads wait for its answer.
    var downloadQuestion: Task<Bool, Never>?
    /// The main-frame navigation allowed last was Koru's own load.
    var lastAllowedWasKoru = false
    /// Counts main-frame navigations allowed, and which count each provisional load started under,
    /// so an older load that gives way to a newer one can't end the wait for the newer one.
    var allowedLoads = 0
    var provisionalLoads: [ObjectIdentifier: Int] = [:]
    var crashes = CrashPolicy()
    /// Times this page's web content process ended, for the top-site sweep's report.
    public internal(set) var webProcessTerminations = 0
    /// The page's frames that agents' tools can reach, numbered from 1 as they appear (0 is the page itself).
    var agentFrames: [AgentFrame] = []
    var nextAgentFrame = 1
    /// The `alert`, `confirm` or `prompt` the page waits on for an agent's answer; see
    /// PageController+Dialogs.swift.
    public internal(set) var agentDialog: AgentDialog?
    var agentDialogAnswer: CheckedContinuation<AgentDialogAnswer, Never>?
    /// Dialogs of a page off screen, waiting until it's shown. Each learns whether it may show.
    var waitingDialogs: [CheckedContinuation<Bool, Never>] = []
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
    /// Right-click a link › Open Link Beside: the owner shows it beside this page, in split view.
    /// Without a handler the menu doesn't offer it. See PageWebView.swift.
    public var onOpenLinkBeside: ((URL) -> Void)?
    /// The link under the last right-click, for Open Link Beside.
    var menuLink: URL?
    /// Split view's synced scrolling: the page reports how far down it is, 0 to 1, and follows
    /// `scroll(toFraction:)`. See PageController+Signals.swift.
    public var syncsScroll = false { didSet { if syncsScroll != oldValue { applyScrollSync() } } }
    public var onScrollFraction: ((Double) -> Void)?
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

    /// For the benchmarks on CI, whose window is covered: WebKit treats pages in a covered window
    /// as hidden and aligns their timers to a second, so a new tab took ~170 ms or ~1050 ms at
    /// random. People look at the window they use, so the benchmarks measure pages as visible.
    public static var ignoresWindowOcclusion = false

    /// WebKit's switch for that (`_windowOcclusionDetectionEnabled`), set by name; skipped when
    /// this WebKit doesn't have it.
    private static func ignoreWindowOcclusion(_ webView: WKWebView) {
        var applied: [String] = []
        // Called directly: key-value coding would look for `set_windowOcclusion…` and throw.
        if turnOff("_setWindowOcclusionDetectionEnabled:", on: webView) { applied.append("occlusion") }
        // Hidden pages' timers aligned to a second, and their process suppressed.
        let preferences = webView.configuration.preferences
        for name in ["_setHiddenPageDOMTimerThrottlingEnabled:", "_setPageVisibilityBasedProcessSuppressionEnabled:"]
            where turnOff(name, on: preferences) { applied.append(name) }
        webView.configuration.preferences.inactiveSchedulingPolicy = .none
        if !reportedOcclusionSwitches {
            reportedOcclusionSwitches = true
            print("Benchmark: WebKit switches turned off: \(applied.isEmpty ? "none" : applied.joined(separator: ", "))")
        }
    }

    private static var reportedOcclusionSwitches = false

    private static func turnOff(_ name: String, on object: NSObject) -> Bool {
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector) else { return false }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(object.method(for: selector), to: Setter.self)(object, selector, false)
        return true
    }

    public init(configuration: WKWebViewConfiguration) {
        let view = PageWebView(frame: .zero, configuration: configuration)
        webView = view
        super.init()
        view.onWindowChange = { [weak self] in self?.showWaitingDialogs() }
        view.page = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.isInspectable = true
        webView.underPageBackgroundColor = .windowBackgroundColor
        if Self.ignoresWindowOcclusion { Self.ignoreWindowOcclusion(webView) }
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
              url.scheme?.lowercased() == "http", let host = url.host?.lowercased(), !host.isEmpty, !siteRequiresHTTPS(host) else {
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
    /// `marker` is the read's code, for the lines that start each frame's part.
    public func agentContent(_ kind: PageReadKind, marker: String) async -> String {
        let answers = await everyFrame(kind.input())
        return String(PageFrames.content(kind, answers: answers, marker: marker).prefix(PageReadRange.collectLimit))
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

    func refreshState() {
        // While a new page hasn't arrived, the address stays the one on screen. A tab with nothing
        // on screen yet (a popup) shows only an address Koru asked for itself, never the one a page
        // asked for: its opener can write into the blank popup while that load hangs.
        // An error page at a stand-in address shows the address that failed.
        let shownURL = webView.url.map { url in
            if let failed = failure?.url, url == ErrorPageAddress.standIn(for: failed) { return failed }
            return ErrorPageAddress.shown(url)
        }
        if !loadIsPending { committedURL = shownURL }
        let next = PageState(
            url: loadIsPending ? (committedURL ?? koruLoad) : shownURL,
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
            themeColor: webView.themeColor.flatMap { PageColor($0) },
            hasWaitingDialog: !waitingDialogs.isEmpty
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
        if !waitingDialogs.isEmpty { return true }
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
    func findIcon() {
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

    func openInNewPage(_ request: URLRequest, inBackground: Bool) {
        guard let onOpenNewPage else { return }
        let page = PageController(configuration: webView.configuration)
        onOpenNewPage(page, inBackground)
        page.webView.load(request)
    }
}
