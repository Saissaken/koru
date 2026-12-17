import BrowserCore
import WebKit

/// `media.speedUp`, `media.slowDown`, `media.resetSpeed` on a page: the video in the page, else
/// in the frame that played sound last (an embedded player).
extension PageController {
    /// Changes the speed of the media you're watching. Nil when the page has none.
    public func changeVideoSpeed(_ change: VideoSpeed.Change) async -> Double? {
        var frames: [WKFrameInfo?] = [nil]
        if let frame = soundFrame, !frame.isMainFrame { frames.append(frame) }
        for frame in frames {
            guard let current = await videoSpeed(in: frame, setting: nil) else { continue }
            return await videoSpeed(in: frame, setting: VideoSpeed.rate(after: change, from: current))
        }
        return nil
    }

    /// Runs in Koru's signals world, so the page can't see or change the script.
    private func videoSpeed(in frame: WKFrameInfo?, setting rate: Double?) async -> Double? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Double?, Never>) in
            let arguments: [String: Any] = ["rate": rate.map { $0 as Any } ?? NSNull()]
            webView.callAsyncJavaScript(VideoSpeed.script, arguments: arguments, in: frame, in: Self.signalsWorld) { result in
                MainActor.assumeIsolated {
                    let value = (try? result.get()) as? Double
                    continuation.resume(returning: value.flatMap { $0 < 0 ? nil : $0 })
                }
            }
        }
    }
}
