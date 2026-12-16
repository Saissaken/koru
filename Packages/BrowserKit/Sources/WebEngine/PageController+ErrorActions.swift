import BrowserCore
import WebKit

/// Receives clicks on an error page's secondary buttons (Go Back, Search, Show Certificate, Visit Anyway, Continue to HTTP Site).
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

    /// Connects the buttons of the error page that just finished loading.
    func attachErrorActions() {
        guard !errorActions.isEmpty else { return }
        webView.evaluateJavaScript(Self.errorActionsScript, in: nil, in: Self.errorActionsWorld) { _ in }
    }

    /// Whether Back on an error page leads to another page: the one before the address that failed.
    func errorPageCanGoBack(for url: URL?) -> Bool {
        let list = webView.backForwardList
        if let current = list.currentItem, current.url != url { return true }
        return list.backItem != nil
    }

    /// The words of an error page's secondary button.
    static func buttonTitle(for action: ErrorPageAction) -> String {
        switch action {
        case .goBack: String(localized: "Go Back")
        case .showCertificate: String(localized: "Show Certificate")
        case .search(let query): String(localized: "Search for \(query)")
        case .visitAnyway: String(localized: "Visit Anyway")
        case .continueOverHTTP: String(localized: "Continue to HTTP Site")
        }
    }
}
