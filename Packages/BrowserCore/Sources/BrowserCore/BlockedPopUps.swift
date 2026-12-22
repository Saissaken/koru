import Foundation

/// Pop-ups a page tried to open and didn't get: no click just before (WebKit's rule) or a site set
/// to Block. A small icon by the address lists them, each with Open. They stay until the tab goes
/// to another site or closes, like Chrome's.
public struct BlockedPopUpList: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let tab: Tab.ID
        public let url: URL
        /// The site of the page that tried; leaving it clears the entry.
        public let pageSite: String?
    }

    /// At most this many per tab: the newest stay, so a page opening hundreds can't grow the list.
    public static let limitPerTab = 5
    /// Longer addresses aren't kept: no real pop-up needs one, and the menu has to show it.
    public static let maxURLLength = 4_096

    public private(set) var entries: [Entry] = []

    public init() {}

    /// Remembers a blocked pop-up. Only web addresses: a blank window a script would write into
    /// can't be opened later, and other schemes (`javascript:`, `file:`) never open from a page.
    /// Addresses with a user name or password are dropped, since they hide the real site.
    /// Returns whether the list changed.
    @discardableResult
    public mutating func add(_ url: URL, tab: Tab.ID, pageSite: String?) -> Bool {
        guard Self.canOpen(url) else { return false }
        entries.removeAll { $0.tab == tab && $0.url == url }
        entries.append(Entry(tab: tab, url: url, pageSite: pageSite))
        let mine = entries.filter { $0.tab == tab }
        if mine.count > Self.limitPerTab, let oldest = mine.first {
            entries.removeAll { $0 == oldest }
        }
        return true
    }

    /// A tab's blocked pop-ups, newest first, for the menu by the address.
    public func blocked(in tab: Tab.ID) -> [URL] {
        entries.filter { $0.tab == tab }.reversed().map(\.url)
    }

    /// Takes one out, the newest when `url` is nil, to open it. Nil when the tab has no such pop-up.
    public mutating func take(_ url: URL?, in tab: Tab.ID) -> URL? {
        guard let index = entries.lastIndex(where: { $0.tab == tab && (url == nil || $0.url == url) }) else { return nil }
        return entries.remove(at: index).url
    }

    /// The tab went to another site (or closed, with `site` nil): its pop-ups are forgotten.
    /// Returns whether the list changed.
    @discardableResult
    public mutating func leave(_ tab: Tab.ID, to site: String?) -> Bool {
        let before = entries.count
        entries.removeAll { $0.tab == tab && (site == nil || $0.pageSite != site) }
        return entries.count != before
    }

    static func canOpen(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return false }
        return url.absoluteString.count <= maxURLLength
    }
}
