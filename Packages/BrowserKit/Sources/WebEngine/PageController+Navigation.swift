import AppKit
import BrowserCore
import WebKit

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
        if navigationAction.targetFrame?.isMainFrame ?? true {
            trace("decide \(navigationAction.request.url?.absoluteString ?? "none"): \(policy == .allow ? "allow" : policy == .cancel ? "cancel" : "other")")
        }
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
        // WebKit never connects to these ports, and shows a blank page instead of failing: say why.
        if ErrorPageAddress.isRefused(url) {
            Task { @MainActor [weak self] in self?.showError(.badAddress, for: url) }
            return .cancel
        }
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
            reissue(request)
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
                reissue(request)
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
            loadedPageStatus = nil
            // Only Koru's own error page arrives from a stand-in, never a server answering for it.
            if let url = navigationResponse.response.url, ErrorPageAddress.isStandIn(url), errorPageStandIn == nil { return .cancel }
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
        trace("start \(webView.url?.absoluteString ?? "none")")
        if let navigation { provisionalLoads[ObjectIdentifier(navigation)] = allowedLoads }
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        trace("commit")
        // A new page: its frames will say hello again.
        agentFrames.removeAll()
        if let navigation { provisionalLoads[ObjectIdentifier(navigation)] = nil }
        loadIsPending = false
        errorPageStandIn = nil
        interruptions.pageDidCommit(host: webView.url?.host, startedByKoru: koruLoad != nil)
        koruLoad = nil
        if navigation !== errorNavigation { certificateBypassed = pageUsesAcceptedCertificate() }
        refreshState()
        guard navigation !== errorNavigation else { return }
        if let url = webView.url, let failed = ErrorPageAddress.failedAddress(behind: url) {
            // Back or Forward brought a stand-in error page back from WebKit's cache: still that error.
            failure = (.badAddress, failed)
            errorActions = PageFailure.badAddress.actions(for: failed, canGoBack: errorPageCanGoBack(for: failed), hasCertificate: false)
            refreshState()
            return
        }
        if failure != nil {
            failure = nil
            errorActions = []
            refreshState()
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        trace("finish")
        if navigation === errorNavigation {
            errorNavigation = nil
            attachErrorActions()
            return
        }
        findIcon()
        let succeeded = (mainFrameStatus ?? 200) < 400 && failure == nil
        if let status = mainFrameStatus, status >= 400 { checkForEmptyErrorPage(status: status) }
        loadedPageStatus = mainFrameStatus
        mainFrameStatus = nil
        if succeeded { onLoadFinished?() }
        if syncsScroll { applyScrollSync() }
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        trace("fail before commit: \((error as NSError).code)")
        // A load that gave way to a newer one (a page starting a second load right after a first)
        // doesn't end the wait: otherwise the newer, still pending address would show.
        let startedUnder = navigation.flatMap { provisionalLoads.removeValue(forKey: ObjectIdentifier($0)) }
        if startedUnder == nil || startedUnder == allowedLoads { loadIsPending = false }
        if navigation === errorNavigation { return errorPageFailed(error) }
        handleLoadFailure(error, afterCommit: false)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        trace("fail after commit: \((error as NSError).code)")
        handleLoadFailure(error, afterCommit: true)
    }

    /// The page's web process ended (a crash, or macOS reclaiming memory). A tab that isn't on
    /// screen goes to sleep instead, and reloads when you open it. One on screen reloads, and
    /// `onReloadAfterCrash` lets a toast say why, unless it keeps crashing: then its error page
    /// says so. Reloading without a limit used to hammer heavy sites with requests until they
    /// rate-limited the browser.
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        trace("web process ended")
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

// MARK: Errors and links to other apps

extension PageController {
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
        // Back, Forward or a restored tab went to an error page's stand-in, which never resolves:
        // that error page again.
        if let url, let failed = ErrorPageAddress.failedAddress(behind: url) {
            showError(.badAddress, for: failed)
            return
        }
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
}

extension PageController {
    /// Loads a request again in place of the one being decided. The load starts after the cancel
    /// is answered: started inside the decision, it sometimes never left the ground (the page sat
    /// at progress 0 for 30 s after presenting as Chrome, smoke test 2026-12-24 and 2026-12-31).
    func reissue(_ request: URLRequest) {
        trace("reissue \(request.url?.absoluteString ?? "none")")
        Task { @MainActor [weak self] in self?.webView.load(request) }
    }
}

extension PageController {
    /// The last main-frame navigation events, for the smoke test to print when a page never
    /// loads: it tells a load that never started from one that started and never answered.
    /// Only Debug builds keep them.
    func trace(_ event: String) {
        #if DEBUG
        let time = Date().formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().second().secondFraction(.fractional(2)))
        navigationTrace.append("\(time) \(event)")
        if navigationTrace.count > 8 { navigationTrace.removeFirst(navigationTrace.count - 8) }
        #endif
    }
}
