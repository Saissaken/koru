import BrowserCore
import WebKit

/// Copies what pages write to their console (and errors they don't catch) to Koru, so
/// `page.console` can show it to agents. Lines stay in memory, per tab.
@MainActor
public final class ConsoleBridge: NSObject, WKScriptMessageHandler {
    /// Random per launch: the page world can see it, so a fixed name would tell sites you use Koru.
    public static let handlerName = PageScriptName.random()

    public var onEntry: (_ entry: ConsoleEntry, _ webView: WKWebView) -> Void = { _, _ in }

    public func installHandler(in controller: WKUserContentController) {
        controller.add(self, contentWorld: .page, name: Self.handlerName)
    }

    public static let userScript = WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let webView = message.webView,
              let body = message.body as? [String: Any],
              let levelName = body["level"] as? String, let level = ConsoleEntry.Level(rawValue: levelName) else { return }
        let entry = ConsoleEntry(
            level: level,
            message: body["message"] as? String ?? "",
            source: body["source"] as? String,
            line: (body["line"] as? NSNumber)?.intValue
        )
        onEntry(entry, webView)
    }

    private static let script = """
    (() => {
      const bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers[\(PageScriptName.literal(handlerName))];
      if (!bridge) return;
      let windowStart = 0, sent = 0;
      const text = (value) => {
        if (typeof value === 'string') return value;
        if (value instanceof Error) return value.stack || String(value);
        try { const json = JSON.stringify(value); return json === undefined ? String(value) : json; } catch (e) { return String(value); }
      };
      const send = (level, message, source, line) => {
        const now = Date.now();
        if (now - windowStart > 1000) { windowStart = now; sent = 0; }
        if (++sent > 100) return;
        try { bridge.postMessage({ level, message: String(message).slice(0, 2000), source, line }); } catch (e) {}
      };
      for (const level of ['log', 'info', 'warn', 'error', 'debug']) {
        const original = console[level];
        if (typeof original !== 'function') continue;
        console[level] = function (...args) {
          send(level, args.map(text).join(' '));
          return original.apply(this, args);
        };
      }
      window.addEventListener('error', (event) => {
        send('error', event.message || 'Error', event.filename || undefined, event.lineno || undefined);
      });
      window.addEventListener('unhandledrejection', (event) => {
        send('error', 'Unhandled promise rejection: ' + text(event.reason));
      });
    })();
    """
}
