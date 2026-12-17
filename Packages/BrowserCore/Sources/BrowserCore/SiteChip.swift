import Foundation

/// The site chip: with the sidebar hidden, nothing on screen names the site or says whether its
/// connection is secure. For a moment after the page moves to another site, or another tab comes
/// to the front, a small chip at the page's top edge shows the host and the lock.
public enum SiteChip {
    /// How long the chip stays before it fades.
    public static let shownFor: Duration = .seconds(2)

    /// What brought the chip up.
    public enum Trigger: Sendable {
        /// The page on screen moved to another address.
        case navigation
        /// Another tab came to the front.
        case tabSwitch
    }

    /// The text the chip shows for a page, as the address pill writes it, or nil for a page with
    /// no site to name (no page, `about:blank`, a `data:` page).
    public static func label(for url: URL?) -> String? {
        guard let url, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false else { return nil }
        return AddressDisplay.text(for: url)
    }

    /// Whether a change of the page on screen brings the chip up. Never with the sidebar showing
    /// (its address pill already says it) or over a video playing full screen. A navigation
    /// shows it only when the site changes, not for every page of the same site.
    public static func shows(label: String?, previous: String?, trigger: Trigger,
                             sidebarVisible: Bool, fullScreenVideo: Bool) -> Bool {
        guard let label, !sidebarVisible, !fullScreenVideo else { return false }
        switch trigger {
        case .navigation: return label != previous
        case .tabSwitch: return true
        }
    }
}
