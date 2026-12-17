import Foundation

/// One page open in two tabs: opening it again goes to the open tab, and Close Duplicate Tabs
/// (`tabs.closeDuplicates`) keeps one of each. Two addresses are the same page when they differ
/// only in http or https, "www.", a trailing slash or the #fragment.
/// See docs/features/duplicate-tabs.md.
extension TabList {
    /// The open tab already showing `url`, the one used most recently; nil when none is.
    public func openTab(showing url: URL) -> Tab.ID? {
        let key = Favorite.pageKey(url)
        return tabs.filter { $0.url.map(Favorite.pageKey) == key }.max { $0.lastActiveAt < $1.lastActiveAt }?.id
    }

    /// The tabs of `listed` that show a page another tab already shows, to close. Of each page the
    /// selected tab stays, else a pinned one, else the one used most recently. Pinned tabs and
    /// `kept` ones (tabs agents work in) are never closed.
    public func duplicateIDs(in listed: [Tab], keeping kept: Set<Tab.ID> = []) -> [Tab.ID] {
        var groups: [String: [Tab]] = [:]
        for tab in listed {
            guard let url = tab.url else { continue }
            groups[Favorite.pageKey(url), default: []].append(tab)
        }
        var closing = Set<Tab.ID>()
        for group in groups.values where group.count > 1 {
            let keeper = group.first { $0.id == selectedID }
                ?? group.first(where: \.isPinned)
                ?? group.max { $0.lastActiveAt < $1.lastActiveAt }
            for tab in group where tab.id != keeper?.id && !tab.isPinned && !kept.contains(tab.id) {
                closing.insert(tab.id)
            }
        }
        // In the list's order, so Undo puts each back above the next.
        return listed.map(\.id).filter(closing.contains)
    }
}
