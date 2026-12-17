import Foundation

/// Video speed from the keyboard and ⌘T: `media.speedUp`, `media.slowDown`, `media.resetSpeed`.
/// Steps through the speeds video players offer, on the video you're watching, and says the new
/// speed for a moment. See docs/features/video-speed.md.
///
/// Pure, so the steps and the script are checked on Linux. WebEngine runs `script` in Koru's own
/// world, in the page and then in the frame that played sound last.
public enum VideoSpeed {
    /// The speeds the commands step through.
    public static let steps: [Double] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    public enum Change: String, Sendable, CaseIterable {
        case faster, slower, reset
    }

    /// The speed after `change`, from `current`. A speed between steps goes to the next one in
    /// that direction; past the last step it stays there.
    public static func rate(after change: Change, from current: Double) -> Double {
        switch change {
        case .reset: 1
        case .faster: steps.first { $0 > current + 0.001 } ?? steps[steps.count - 1]
        case .slower: steps.last { $0 < current - 0.001 } ?? steps[0]
        }
    }

    /// How the toast says a speed: "1×", "1.5×", "0.25×".
    public static func label(_ rate: Double) -> String {
        var text = String(format: "%.2f", rate)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text + "×"
    }

    /// Picks the media you're watching (one that plays, the biggest on screen first; else the
    /// biggest with something loaded) and, with `rate` (a number), sets its speed. Answers
    /// `[speed it has now, 1 if it plays else 0]`, or `[-1, 0]` when the frame has no such media.
    /// `rate` null only reads it.
    public static let script = """
    const media = Array.from(document.querySelectorAll('video, audio')).filter((m) => m.readyState > 0);
    const area = (m) => { const r = m.getBoundingClientRect(); return r.width * r.height; };
    const playing = media.filter((m) => !m.paused && !m.ended);
    const pool = playing.length ? playing : media;
    pool.sort((a, b) => area(b) - area(a));
    const chosen = pool[0];
    if (!chosen) return [-1, 0];
    if (typeof rate === 'number') chosen.playbackRate = rate;
    return [chosen.playbackRate, playing.length ? 1 : 0];
    """
}
