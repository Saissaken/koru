import BrowserCore
import WebKit

/// `media.speedUp`, `media.slowDown`, `media.resetSpeed` on a page: the media in the page or in
/// the frame that played sound last (an embedded player), the one that plays first.
extension PageController {
    /// Changes the speed of the media you're watching. Nil when the page has none.
    public func changeVideoSpeed(_ change: VideoSpeed.Change) async -> Double? {
        var frames: [WKFrameInfo?] = [nil]
        if let frame = soundFrame, !frame.isMainFrame { frames.append(frame) }
        var found: [(frame: WKFrameInfo?, rate: Double, playing: Bool)] = []
        for frame in frames {
            if let media = await videoSpeed(in: frame, setting: nil) { found.append((frame, media.rate, media.playing)) }
        }
        // A muted clip in the page doesn't beat the embedded player you hear.
        guard let chosen = found.first(where: \.playing) ?? found.first else { return nil }
        return await videoSpeed(in: chosen.frame, setting: VideoSpeed.rate(after: change, from: chosen.rate))?.rate
    }

    /// Runs in Koru's signals world, so the page can't see or change the script.
    private func videoSpeed(in frame: WKFrameInfo?, setting rate: Double?) async -> (rate: Double, playing: Bool)? {
        await withCheckedContinuation { (continuation: CheckedContinuation<(rate: Double, playing: Bool)?, Never>) in
            let arguments: [String: Any] = ["rate": rate.map { $0 as Any } ?? NSNull()]
            webView.callAsyncJavaScript(VideoSpeed.script, arguments: arguments, in: frame, in: Self.signalsWorld) { result in
                MainActor.assumeIsolated {
                    let answer = (try? result.get()) as? [Double] ?? []
                    guard answer.count == 2, answer[0] >= 0 else { return continuation.resume(returning: nil) }
                    continuation.resume(returning: (answer[0], answer[1] == 1))
                }
            }
        }
    }
}
