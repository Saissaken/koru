import BrowserCore
import WebKit

/// ⌘T "Picture in Picture": the video floats in a window of its own, the way the button in
/// WebKit's own video controls does it, on sites that hide those controls too.
extension PageController {
    /// Pops the page's video out, or puts it back: the main frame first, then the frame that
    /// played sound last, for videos embedded from another site.
    public func togglePictureInPicture() async -> PictureInPicture.Outcome {
        let main = await pictureInPicture(in: nil)
        guard main == .noVideo || main == .refused, let frame = soundFrame, !frame.isMainFrame else { return main }
        return PictureInPicture.combine([main, await pictureInPicture(in: frame)])
    }

    /// Runs in Koru's signals world, so the page can't see or change the script. WebKit counts
    /// a script Koru runs as a click, which `requestPictureInPicture` needs.
    private func pictureInPicture(in frame: WKFrameInfo?) async -> PictureInPicture.Outcome {
        await withCheckedContinuation { (continuation: CheckedContinuation<PictureInPicture.Outcome, Never>) in
            webView.callAsyncJavaScript(PictureInPicture.script, arguments: [:], in: frame, in: Self.signalsWorld) { result in
                MainActor.assumeIsolated {
                    continuation.resume(returning: PictureInPicture.Outcome(answer: try? result.get()))
                }
            }
        }
    }
}
