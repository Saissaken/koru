import Foundation

/// What File › Share… (`page.share`) sends: the page's address, when it has one worth sending.
public enum PageShare {
    /// The address to share, or nil for a blank tab or one of Koru's own pages.
    public static func shareableURL(_ url: URL?) -> URL? {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}
