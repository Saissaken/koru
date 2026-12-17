import Foundation

/// One page open in two tabs: opening it again goes to the open tab, and Close Duplicate Tabs
/// (`tabs.closeDuplicates`) keeps one of each. Two tabs show the same page when their addresses
/// differ only in http or https, "www.", a trailing slash or a #fragment that isn't an app's route
/// (`#/inbox`, `#!/inbox`), and they're in the same container.
/// See docs/features/duplicate-tabs.md.
extension Tab {
    /// What makes two tabs the same page; nil for a tab with no page.
    var samePageKey: String? { url.map { Self.pageKey($0) + "|" + (containerID?.uuidString ?? "") } }

    static func pageKey(_ url: URL) -> String {
        let key = Favorite.pageKey(url)
        // Apps that route with the fragment show another view for each one.
        guard let fragment = url.fragment, fragment.hasPrefix("/") || fragment.hasPrefix("!") else { return key }
        return key + "#" + fragment
    }
}

extension TabList {
    /// The tab already showing `url` outside containers, the one used most recently; nil when none
    /// is. `excluding`: tabs not to go to (tabs agents work in).
    public func openTab(showing url: URL, excluding: Set<Tab.ID> = []) -> Tab.ID? {
        let key = Tab(url: url).samePageKey
        return tabs.filter { $0.samePageKey == key && !excluding.contains($0.id) }.max { $0.lastActiveAt < $1.lastActiveAt }?.id
    }

    /// The tabs of `listed` that show a page another tab already shows, to close. Of each page the
    /// selected tab stays, else a pinned one, else the one used most recently. Pinned tabs and
    /// `kept` ones (tabs agents work in) are never closed.
    public func duplicateIDs(in listed: [Tab], keeping kept: Set<Tab.ID> = []) -> [Tab.ID] {
        var groups: [String: [Tab]] = [:]
        for tab in listed {
            guard let key = tab.samePageKey else { continue }
            groups[key, default: []].append(tab)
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
