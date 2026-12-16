import Foundation

/// ⌘T "Picture in Picture" (`media.pictureInPicture`): pops a page's video out into a floating
/// window, or puts it back. Only when you ask: Koru never does it by itself when you leave a tab.
///
/// Pure, so the script and its answers are checked on Linux. WebEngine runs `script` with
/// `callAsyncJavaScript` in Koru's own world, in the page and then in the frame that played last;
/// WebKit counts that call as a click, so the page's `requestPictureInPicture` is allowed.
public enum PictureInPicture {
    /// What the script did in one frame.
    public enum Outcome: String, Sendable, CaseIterable {
        /// A video is in the floating window now.
        case opened
        /// The floating window closed and the video went back to the page.
        case closed
        /// No video with a picture in this frame.
        case noVideo
        /// The site or WebKit refused it.
        case refused

        /// Reads the script's answer; anything else counts as no video.
        public init(answer: Any?) {
            self = (answer as? String).flatMap(Outcome.init(rawValue:)) ?? .noVideo
        }

        /// What ⌘T says afterwards.
        public var message: String {
            switch self {
            case .opened: String(localized: "Video in Picture in Picture.")
            case .closed: String(localized: "Picture in Picture closed.")
            case .noVideo: String(localized: "No video on this page.")
            case .refused: String(localized: "This site doesn't allow Picture in Picture.")
            }
        }
    }

    /// Closes the floating window if this frame has one. Otherwise picks the video to pop out:
    /// one that plays, the biggest on screen, else the biggest that has a picture at all.
    /// The standard API first; WebKit's own presentation mode where a site turned the standard
    /// one off or the element doesn't have it.
    public static let script = """
    const videos = Array.from(document.querySelectorAll('video'));
    const floating = document.pictureInPictureElement
      || videos.find((v) => v.webkitPresentationMode === 'picture-in-picture');
    if (floating) {
      if (document.pictureInPictureElement && document.exitPictureInPicture) {
        await document.exitPictureInPicture();
      } else {
        floating.webkitSetPresentationMode('inline');
      }
      return 'closed';
    }
    const area = (v) => { const r = v.getBoundingClientRect(); return r.width * r.height; };
    const withPicture = videos.filter((v) => v.readyState > 0 && v.videoWidth > 0);
    const playing = withPicture.filter((v) => !v.paused && !v.ended);
    const pool = playing.length ? playing : withPicture;
    pool.sort((a, b) => area(b) - area(a));
    const video = pool[0];
    if (!video) return 'noVideo';
    try {
      if (video.requestPictureInPicture && !video.disablePictureInPicture) {
        await video.requestPictureInPicture();
      } else if (video.webkitSupportsPresentationMode && video.webkitSupportsPresentationMode('picture-in-picture')) {
        video.webkitSetPresentationMode('picture-in-picture');
      } else {
        return 'refused';
      }
      return 'opened';
    } catch (e) {
      return 'refused';
    }
    """

    /// The answer for the whole tab from each frame's, in the order they ran: the first frame
    /// that did something wins; a refusal beats "no video".
    public static func combine(_ outcomes: [Outcome]) -> Outcome {
        if let done = outcomes.first(where: { $0 == .opened || $0 == .closed }) { return done }
        return outcomes.contains(.refused) ? .refused : .noVideo
    }
}
