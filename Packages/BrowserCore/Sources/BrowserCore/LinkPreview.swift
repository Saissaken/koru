import Foundation

/// The address of the link under the pointer, shown at the bottom of the page.
/// It waits a moment before it appears, so sweeping across a page shows nothing, then follows
/// the pointer from link to link at once, and lingers briefly between links so it never flickers.
public struct LinkPreview: Equatable, Sendable {
    /// How long the pointer rests on a link before its address appears.
    public static let showDelay: TimeInterval = 0.25
    /// How long the address stays after the pointer leaves a link, in case it lands on another.
    public static let hideDelay: TimeInterval = 0.2

    /// The text on screen. Nil while nothing shows.
    public private(set) var text: String?
    /// The link under the pointer that isn't on screen yet.
    private var waiting: String?
    /// When to show `waiting`, or to hide `text`.
    public private(set) var deadline: Date?

    public init() {}

    /// The pointer moved onto a link, or off every link (nil). Call `tick` at `deadline`.
    public mutating func hover(_ url: URL?, at now: Date) {
        guard let url, let shown = Self.displayable(url) else {
            waiting = nil
            deadline = text == nil ? nil : now.addingTimeInterval(Self.hideDelay)
            return
        }
        if text != nil {
            text = shown
            waiting = nil
            deadline = nil
        } else if waiting != shown {
            waiting = shown
            deadline = now.addingTimeInterval(Self.showDelay)
        }
    }

    /// Shows or hides the text once its time has come.
    public mutating func tick(at now: Date) {
        guard let deadline, now >= deadline else { return }
        self.deadline = nil
        if let waiting {
            text = waiting
            self.waiting = nil
        } else {
            text = nil
        }
    }

    /// Hides it at once, like when the tab changes or the page goes away.
    public mutating func reset() {
        text = nil
        waiting = nil
        deadline = nil
    }

    /// What a link shows, or nil for links that only run script.
    static func displayable(_ url: URL) -> String? {
        url.scheme?.lowercased() == "javascript" ? nil : text(for: url)
    }

    /// An address as people read it: no `https://` (plain `http://` stays, as a warning), no `www.` or lone trailing slash, and the path
    /// decoded, so spaces and accents read as such. The site part is never decoded, so a link
    /// can't dress up as another site; one with a user name shows in full. Other schemes, like
    /// `mailto:`, stay as they are.
    public static func text(for url: URL) -> String {
        let scheme = url.scheme?.lowercased()
        guard scheme == "https" || scheme == "http",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), var host = parts.percentEncodedHost,
              parts.percentEncodedUser == nil, parts.percentEncodedPassword == nil else { return url.absoluteString }
        if host.lowercased().hasPrefix("www.") { host.removeFirst(4) }
        if let port = parts.port { host += ":\(port)" }
        var rest = parts.percentEncodedPath
        if let query = parts.percentEncodedQuery { rest += "?" + query }
        if let fragment = parts.percentEncodedFragment { rest += "#" + fragment }
        if rest == "/" { rest = "" }
        let decoded = rest.removingPercentEncoding ?? rest
        // Line breaks and other invisible characters would hide the rest of the address.
        let readable = decoded.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } ? rest : decoded
        return (scheme == "http" ? "http://" : "") + host + readable
    }
}
