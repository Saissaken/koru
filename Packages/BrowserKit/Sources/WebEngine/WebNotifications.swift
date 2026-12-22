import BrowserCore
import WebKit

/// A notification a page asked to show with `new Notification(…)`.
public struct WebNotification: Sendable, Equatable {
    /// Made by the page script; used to close it and to report clicks back.
    public var id: String
    public var site: String
    public var title: String
    public var body: String
    /// A notification with the same tag replaces the previous one, as the web standard says.
    public var tag: String
    public var isSilent: Bool
}

/// The Web Notifications API for pages. WKWebView has none of its own, so a small script gives
/// pages `Notification` and `Notification.requestPermission()` and talks to this bridge. The
/// bridge checks the site's permission itself, so a page can't allow itself.
/// Works while the site's tab is open; push messages with the tab closed need service worker
/// push, which WebKit doesn't offer to other apps.
@MainActor
public final class NotificationBridge: NSObject, WKScriptMessageHandlerWithReply {
    /// Random per launch, like the page function below: the page world can see both, so fixed
    /// names would tell sites you use Koru.
    public static let handlerName = PageScriptName.random()
    static let eventFunctionName = PageScriptName.random()

    /// The site's permission right now.
    public var permission: (_ site: String) -> PermissionDecision = { _ in .ask }
    /// The page called `requestPermission()` and the site has no decision yet: ask the person.
    public var request: (_ request: PermissionRequest, _ webView: WKWebView) async -> Bool = { _, _ in false }
    /// Show a notification. The site is allowed.
    public var show: (_ notification: WebNotification, _ webView: WKWebView) -> Void = { _, _ in }
    /// The page closed a notification it showed. Only the site's own notifications can be closed.
    public var close: (_ site: String, _ id: String) -> Void = { _, _ in }

    /// Adds the script and the message handler. Scripts are removed and added again when
    /// features change, so the script is added with them; the handler only once.
    public func installHandler(in controller: WKUserContentController) {
        controller.addScriptMessageHandler(self, contentWorld: .page, name: Self.handlerName)
    }

    public static let userScript = WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)

    /// Tells the page a notification was clicked or went away, so its `onclick` or `onclose` runs.
    public static func deliver(_ event: String, for id: String, in page: PageController) async {
        let function = "window[\(PageScriptName.literal(eventFunctionName))]"
        _ = await page.pageValue("\(function) && \(function)(id, type); return true", arguments: ["id": id, "type": event])
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard message.frameInfo.isMainFrame,
              let webView = message.webView,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return (nil, "Not available here.") }
        let origin = message.frameInfo.securityOrigin
        // Any script can post here, so the page-side secure-context check doesn't count: an HTTP
        // page that a network attacker rewrote must not ask or notify as the site.
        guard PageBridge.isSecureContext(scheme: origin.protocol, host: origin.host),
              let site = SitePermissionStore.requestingSite(host: origin.host, port: origin.port, scheme: origin.protocol) else {
            if type == "show" { return (false, nil) }
            return ("denied", nil)
        }
        switch type {
        case "state":
            return (Self.webName(permission(site)), nil)
        case "request":
            let current = permission(site)
            guard current == .ask else { return (Self.webName(current), nil) }
            let asked = PermissionRequest(
                site: site, permissions: [.notifications], isVisible: webView.window?.isVisible == true,
                hasUserGesture: UserInputTracker.hadRecentInput(in: webView)
            )
            let allowed = await request(asked, webView)
            return (allowed ? "granted" : Self.webName(permission(site)), nil)
        case "show":
            guard permission(site) == .allow, let id = body["id"] as? String, PageBridge.isValidNotificationID(id) else { return (false, nil) }
            let notification = WebNotification(
                id: id, site: site,
                title: PageBridge.displayText(body["title"] as? String ?? "", limit: 200),
                body: PageBridge.displayText(body["body"] as? String ?? "", limit: 1_000, keepsLineBreaks: true),
                tag: PageBridge.displayText(body["tag"] as? String ?? "", limit: 200),
                isSilent: body["silent"] as? Bool ?? false
            )
            show(notification, webView)
            return (true, nil)
        case "close":
            if let id = body["id"] as? String, PageBridge.isValidNotificationID(id) { close(site, id) }
            return (true, nil)
        default:
            return (nil, "Unknown message.")
        }
    }

    /// `Notification.permission` values: granted, denied or default.
    static func webName(_ decision: PermissionDecision) -> String {
        switch decision {
        case .allow: "granted"
        case .deny: "denied"
        case .ask: "default"
        }
    }

    private static let script = """
    (() => {
      const bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers[\(PageScriptName.literal(handlerName))];
      if (!bridge || !window.isSecureContext) return;
      const post = (message) => bridge.postMessage(message);
      const live = new Map();
      let permission = 'default';
      // Kept outside the objects, so the page sees no Koru names on a notification.
      const ids = new WeakMap();
      const fire = (notification, type) => {
        const event = new Event(type, { cancelable: type === 'click' });
        const handler = notification['on' + type];
        if (typeof handler === 'function') handler.call(notification, event);
        notification.dispatchEvent(event);
      };
      post({ type: 'state' }).then((state) => { permission = state; }, () => {});

      class Notification extends EventTarget {
        constructor(title, options = {}) {
          super();
          if (arguments.length === 0) throw new TypeError("Failed to construct 'Notification': 1 argument required.");
          options = options || {};
          this.title = String(title);
          this.body = options.body == null ? '' : String(options.body);
          this.tag = options.tag == null ? '' : String(options.tag);
          this.icon = options.icon == null ? '' : String(options.icon);
          this.data = options.data === undefined ? null : options.data;
          this.silent = !!options.silent;
          this.requireInteraction = !!options.requireInteraction;
          this.dir = options.dir || 'auto';
          this.lang = options.lang || '';
          this.onclick = this.onshow = this.onclose = this.onerror = null;
          const id = (crypto.randomUUID && crypto.randomUUID()) || String(Math.random()).slice(2);
          ids.set(this, id);
          live.set(id, this);
          post({ type: 'show', id, title: this.title, body: this.body, tag: this.tag, silent: this.silent })
            .then((shown) => { if (!shown) live.delete(id); fire(this, shown ? 'show' : 'error'); },
                  () => { live.delete(id); fire(this, 'error'); });
        }
        close() {
          if (!live.delete(ids.get(this))) return;
          post({ type: 'close', id: ids.get(this) }).catch(() => {});
          fire(this, 'close');
        }
        static get permission() { return permission; }
        static get maxActions() { return 0; }
        static requestPermission(callback) {
          const answer = post({ type: 'request' }).then((state) => { permission = state; return state; }, () => permission);
          if (typeof callback === 'function') answer.then(callback);
          return answer;
        }
      }
      Object.defineProperty(window, 'Notification', { value: Notification, writable: true, configurable: true });
      Object.defineProperty(window, \(PageScriptName.literal(eventFunctionName)), {
        value: (id, type) => {
          const notification = live.get(id);
          if (!notification) return;
          if (type !== 'click') live.delete(id);
          if (type === 'click') window.focus();
          fire(notification, type);
        }
      });

      const permissions = navigator.permissions;
      if (permissions && permissions.query) {
        const query = permissions.query.bind(permissions);
        permissions.query = (descriptor) => {
          if (!descriptor || descriptor.name !== 'notifications') return query(descriptor);
          const status = new EventTarget();
          const state = permission === 'default' ? 'prompt' : permission;
          Object.defineProperties(status, { state: { value: state }, name: { value: 'notifications' } });
          status.onchange = null;
          return Promise.resolve(status);
        };
      }
    })();
    """
}
