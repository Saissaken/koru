import WebKit

extension PageController {
    /// Whether media plays, asked of the web process: one stuck in a loop never answers, which
    /// counts as not playing after `timeout`.
    func isPlayingMedia(timeout: Duration) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let answer = PageAnswer<Bool>(continuation)
            webView.requestMediaPlaybackState { state in
                MainActor.assumeIsolated { answer.give(state == .playing) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                answer.give(false)
            }
        }
    }
}

/// Hands a page's answer to the one waiting for it once: the answer or the timeout, whichever comes first.
@MainActor
final class PageAnswer<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?

    init(_ continuation: CheckedContinuation<Value, Never>) { self.continuation = continuation }

    func give(_ value: Value) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
