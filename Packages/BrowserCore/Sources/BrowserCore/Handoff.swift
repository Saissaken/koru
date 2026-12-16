import Foundation

/// Handoff: the page in front shows up on the user's iPhone and iPad, to open there.
/// The app publishes it as an `NSUserActivity` of type `NSUserActivityTypeBrowsingWeb`.
public enum Handoff {
    /// What the other device gets: a web address and a title for its banner.
    public struct Page: Equatable, Sendable {
        public let url: URL
        public let title: String
    }

    /// The page to offer, or nil when nothing should leave this Mac: Handoff is off, the window
    /// is private, or the page isn't a plain web page another device could open.
    public static func page(url: URL?, title: String, isPrivate: Bool, isEnabled: Bool) -> Page? {
        guard isEnabled, !isPrivate, let url, let shareable = shareableURL(url) else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Page(url: shareable, title: trimmed.isEmpty ? (shareable.host ?? shareable.absoluteString) : trimmed)
    }

    /// An `http` or `https` address with a host, without a user name or password in it.
    /// `NSUserActivity.webpageURL` only takes those schemes; local files, `about:` and Koru's
    /// own pages stay on this Mac.
    static func shareableURL(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty else { return nil }
        parts.user = nil
        parts.password = nil
        return parts.url
    }
}
