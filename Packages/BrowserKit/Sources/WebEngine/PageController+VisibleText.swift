import WebKit

extension PageController {
    /// The main frame's visible text, for watching a page for changes (price drops, back in
    /// stock). Runs in Koru's own script world, so the page can't intercept it. Agents read pages
    /// with `agentContent(_:marker:)` instead, which also covers frames and leaves hidden text out.
    public func visibleText(limit: Int = 200_000) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.evaluateJavaScript("document.body ? document.body.innerText : ''", in: nil, in: .defaultClient) { result in
                let text = (try? result.get()) as? String ?? ""
                continuation.resume(returning: String(text.prefix(limit)))
            }
        }
    }
}
