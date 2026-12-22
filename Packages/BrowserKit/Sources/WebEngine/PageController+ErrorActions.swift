import BrowserCore
import WebKit

/// Receives clicks on an error page's secondary buttons (Go Back, Search, Show Certificate, Visit Anyway, Continue to HTTP Site, Clear Site Data).
final class ErrorActionListener: NSObject, WKScriptMessageHandler {
    static let shared = ErrorActionListener()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let webView = message.webView,
              let page = AgentFrameListener.shared.pages.object(forKey: webView),
              let identifier = message.body as? String else { return }
        page.errorActionClicked(identifier)
    }
}

/// The buttons of Koru's error page besides Try Again. The page is in the web view, so it must not
/// be able to run them on any other page: the script that listens to the buttons runs only in
/// Koru's own world, where pages can't post to its handler, and Koru adds it only once its own
/// error page finished loading. It sends just a button's name, for a real click, and the app runs
/// only an action it offered for the error on screen (`PageController.errorActionClicked`).
extension PageController {
    static let errorActionsWorld = WKContentWorld.world(name: "koru-error-page")
    static let errorActionsMessage = "koruErrorAction"

    static let errorActionsScript = """
    (() => {
      if (window.__koruErrorActions || !document.querySelector('meta[name="koru-error"]')) return;
      window.__koruErrorActions = true;
      for (const button of document.querySelectorAll('button[data-koru-action]')) {
        const name = button.dataset.koruAction;
        button.addEventListener('click', (event) => {
          if (!event.isTrusted) return;
          try { webkit.messageHandlers.koruErrorAction.postMessage(name); } catch (e) {}
        });
      }
    })();
    """

    /// Lets error pages of every page that uses `controller` send their buttons' clicks. Call it
    /// again after removing all script message handlers.
    public static func installErrorActions(in controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: errorActionsMessage, contentWorld: errorActionsWorld)
        controller.add(ErrorActionListener.shared, contentWorld: errorActionsWorld, name: errorActionsMessage)
    }

    /// Shows Koru's own page for a failure, keeping the failed address in the address bar.
    public func showError(_ kind: PageFailure, for url: URL?) {
        let text = Self.text(for: kind)
        errorActions = kind.actions(for: url, canGoBack: errorPageCanGoBack(for: url), hasCertificate: serverTrust != nil,
                                    canVisitAnyway: offersVisitAnyway, requiresHTTPS: kind == .httpsUnavailable && siteRequiresHTTPS(url?.host))
        let buttons = errorActions.map { ErrorPageButton($0, title: Self.buttonTitle(for: $0)) }
        let html = ErrorPage.html(text, url: url, symbol: kind.symbol, retriesWhenOnline: kind.retriesWhenOnline, buttons: buttons)
        failure = (kind, url)
        errorPageHTML = html
        // WebKit refuses the error page at an address it refused to load (a restricted port).
        if let url, !ErrorPageAddress.loadsAt(url) {
            loadErrorPage(at: ErrorPageAddress.standIn(for: url))
        } else if let pageURL = url ?? URL(string: "about:blank") {
            loadErrorPage(at: pageURL)
        }
        refreshState()
    }

    func loadErrorPage(at pageURL: URL) {
        guard let response = HTTPURLResponse(url: pageURL, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "text/html; charset=utf-8"]) else { return }
        errorPageStandIn = ErrorPageAddress.isStandIn(pageURL) ? pageURL : nil
        errorNavigation = webView.loadSimulatedRequest(URLRequest(url: pageURL), response: response, responseData: Data(errorPageHTML.utf8))
    }

    /// A button of the error page on screen was clicked: runs it only if that page offered it.
    func errorActionClicked(_ identifier: String) {
        guard failure != nil, errorNavigation == nil,
              let action = errorActions.first(where: { $0.identifier == identifier }) else { return }
        onErrorAction?(action)
    }

    /// WebKit refused the error page at the failing address too: show it at a stand-in, once,
    /// instead of failing again (and again) on the same address.
    func errorPageFailed(_ error: any Error) {
        errorNavigation = nil
        let error = error as NSError
        let triedStandIn = errorPageStandIn != nil
        errorPageStandIn = nil
        if !triedStandIn, let url = failure?.url, !PageFailure.isIgnorable(domain: error.domain, code: error.code) {
            loadErrorPage(at: ErrorPageAddress.standIn(for: url))
        }
        refreshState()
    }

    /// Connects the buttons of the error page that just finished loading.
    func attachErrorActions() {
        guard !errorActions.isEmpty else { return }
        webView.evaluateJavaScript(Self.errorActionsScript, in: nil, in: Self.errorActionsWorld) { _ in }
    }

    /// Whether Back on an error page leads to another page: the one before the address that failed.
    func errorPageCanGoBack(for url: URL?) -> Bool {
        let list = webView.backForwardList
        if let current = list.currentItem, ErrorPageAddress.shown(current.url) != url { return true }
        return list.backItem != nil
    }

    /// The words of an error page.
    static func text(for kind: PageFailure) -> ErrorPageText {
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

    /// The words of an error page's secondary button.
    static func buttonTitle(for action: ErrorPageAction) -> String {
        switch action {
        case .goBack: String(localized: "Go Back")
        case .showCertificate: String(localized: "Show Certificate")
        case .search(let query): String(localized: "Search for \(query)")
        case .visitAnyway: String(localized: "Visit Anyway")
        case .continueOverHTTP: String(localized: "Continue to HTTP Site")
        case .clearSiteData: String(localized: "Clear Site Data")
        }
    }
}
