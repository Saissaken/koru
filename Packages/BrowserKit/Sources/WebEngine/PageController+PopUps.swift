import BrowserCore
import WebKit

/// Hears `window.open` calls that got no window back, and tells their page.
@MainActor
final class PopUpListener: NSObject, WKScriptMessageHandler {
    static let shared = PopUpListener()

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let page = AgentFrameListener.shared.pages.object(forKey: webView),
              let text = message.body as? String, text.count <= BlockedPopUpList.maxURLLength,
              let url = URL(string: text) else { return }
        page.popUpWasRefused(url)
    }
}

/// "Pop-up blocked": WebKit drops a `window.open` that comes without a click just before, and a
/// site set to Block opens none, but neither tells anyone. A small script in the page's own world
/// (where `window.open` lives) reports the calls that returned no window; the icon by the address
/// then offers to open them. Its message name is random per launch, like the notifications
/// bridge's, so sites can't tell Koru from Safari by it.
extension PageController {
    static let popUpMessage = PageScriptName.random()

    static let popUpScript = """
    (() => {
      const handlers = window.webkit && window.webkit.messageHandlers;
      const bridge = handlers && handlers[\(PageScriptName.literal(popUpMessage))];
      const open = window.open;
      if (!bridge || typeof open !== 'function') return;
      window.open = new Proxy(open, {
        apply(target, self, args) {
          const opened = Reflect.apply(target, self, args);
          if (opened === null) {
            try {
              const raw = args.length > 0 && args[0] !== undefined ? String(args[0]) : '';
              if (raw !== '') bridge.postMessage(new URL(raw, document.baseURI).href);
            } catch (e) {}
          }
          return opened;
        }
      });
    })();
    """

    /// Adds the script to every page that uses `controller`. Call it again after removing all user scripts.
    public static func installPopUpWatch(in controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: popUpMessage, contentWorld: .page)
        controller.add(PopUpListener.shared, contentWorld: .page, name: popUpMessage)
        controller.addUserScript(WKUserScript(source: popUpScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    /// Whether a user script is this one, not a feature's.
    public static func isPopUpWatchScript(_ script: WKUserScript) -> Bool { script.source == popUpScript }

    /// `window.open` gave the page no window. With `noopener` it never does, even when the window
    /// opened, so only a call with no window made for it just now counts as blocked: WebKit asks
    /// for the window inside the call, before this message arrives.
    func popUpWasRefused(_ url: URL, now: Date = Date()) {
        if let opened = lastOpenedWindow, now.timeIntervalSince(opened) < 1 { return }
        onPopUpBlocked?(url)
    }
}
