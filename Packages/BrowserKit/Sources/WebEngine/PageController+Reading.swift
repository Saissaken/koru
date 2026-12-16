import Foundation
import WebKit

/// What a page says, for features that read it, like the on-device AI.
public struct ReadableContent: Decodable, Sendable, Equatable {
    /// The article or main element's text when the page has one that holds most of it, else the body's.
    public var text: String
    /// What the user selected.
    public var selection: String
    /// `<html lang>`, like `en` or `pt-BR`. Empty when the page doesn't say.
    public var language: String
}

extension PageController {
    /// The page's main text without its menus and footers where the page marks them, the selection
    /// and the declared language. Runs in the client world, so the page can't see or change it.
    public func readableContent(limit: Int = 200_000) async -> ReadableContent {
        let script = """
        (() => {
          const body = document.body ? document.body.innerText : '';
          let best = '';
          for (const el of document.querySelectorAll('article, main, [role="main"]')) {
            const t = el.innerText || '';
            if (t.length > best.length) best = t;
          }
          const text = best.length > 600 && best.length > body.length * 0.3 ? best : body;
          const selection = String(window.getSelection ? window.getSelection() : '').trim();
          return JSON.stringify({
            text: text.slice(0, \(limit)),
            selection: selection.slice(0, \(limit)),
            language: document.documentElement.lang || ''
          });
        })()
        """
        let json = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.evaluateJavaScript(script, in: nil, in: .defaultClient) { result in
                continuation.resume(returning: (try? result.get()) as? String ?? "")
            }
        }
        if let content = try? JSONDecoder().decode(ReadableContent.self, from: Data(json.utf8)) { return content }
        return ReadableContent(text: await visibleText(limit: limit), selection: "", language: "")
    }
}
