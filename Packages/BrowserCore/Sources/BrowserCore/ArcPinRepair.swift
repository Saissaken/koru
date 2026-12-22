import Foundation

/// Up to build 362 an import from Arc brought Arc's pinned tabs as everyday ones, so Clean Up and
/// the Archive could close them. This pins them again in profiles imported before, and brings back
/// the ones already closed, by comparing with Arc's own file, which Koru never changes.
public enum ArcPinRepair {
    /// A Koru profile that may have come from Arc, with the tabs it no longer shows.
    public struct Candidate: Sendable {
        public var id: Profile.ID
        public var name: String
        public var tabs: TabList
        public var archived: [Tab]
        public var closed: [Tab]
        /// Tabs held by favorites: they already keep their place.
        public var owned: Set<Tab.ID>

        public init(id: Profile.ID, name: String, tabs: TabList, archived: [Tab] = [], closed: [Tab] = [], owned: Set<Tab.ID> = []) {
            self.id = id
            self.name = name
            self.tabs = tabs
            self.archived = archived
            self.closed = closed
            self.owned = owned
        }

        var known: Set<String> { Set((tabs.tabs + archived + closed).compactMap { $0.url.map(Favorite.pageKey) }) }
    }

    /// What changes in one profile.
    public struct Change: Sendable {
        public var profile: Profile.ID
        public var tabs: TabList
        /// Tabs that came back from the Archive or the recently closed ones: they leave those lists.
        public var reopened: Set<Tab.ID> = []
        /// Everyday tabs that are pinned again.
        public var pinned = 0
        /// Tabs that had been closed and are back.
        public var restored = 0
    }

    /// The changes that put every pinned tab of `spaces` back above the line. Empty when nothing is
    /// missing, so running it twice changes nothing.
    public static func changes(spaces: [ImportedSpace], profiles: [Candidate], now: Date = Date()) -> [Change] {
        let browser = ImportedBrowser(source: .arc, spaces: spaces)
        for mapping in SpaceMapping.allCases {
            let pairs = match(BrowserImport.plan(browser, spaces: mapping, now: now).profiles, with: profiles, byName: mapping == .profiles)
            if !pairs.isEmpty { return pairs.compactMap { repair($0.candidate, like: $0.planned.tabs) } }
        }
        return []
    }

    /// Which profile came from each space: the one with its name (Clean Up may have left it none of
    /// its pages) or, renamed since, the one that knows at least half of them.
    private static func match(_ planned: [PlannedProfile], with profiles: [Candidate], byName: Bool) -> [(planned: PlannedProfile, candidate: Candidate)] {
        let known = profiles.map(\.known)
        var free = Set(profiles.indices)
        var pairs: [(planned: PlannedProfile, candidate: Candidate)] = []
        var waiting: [PlannedProfile] = []
        for plan in planned {
            let pages = keys(plan)
            let named = profiles.indices.filter { byName && free.contains($0) && isNamed(profiles[$0].name, after: plan.name) }.max { a, b in
                // Of two, the one that knows more; then "Work (Arc)", which only an import makes.
                let (first, second) = (known[a].intersection(pages).count, known[b].intersection(pages).count)
                return first == second ? profiles[a].name == plan.name && profiles[b].name != plan.name : first < second
            }
            if let named {
                free.remove(named)
                pairs.append((plan, profiles[named]))
            } else {
                waiting.append(plan)
            }
        }
        for plan in waiting {
            let pages = keys(plan)
            let best = free.map { (index: $0, shared: known[$0].intersection(pages).count) }.max { ($0.shared, $1.index) < ($1.shared, $0.index) }
            guard let best, best.shared * 2 >= pages.count, best.shared > 0 else { continue }
            free.remove(best.index)
            pairs.append((plan, profiles[best.index]))
        }
        return pairs
    }

    private static func keys(_ plan: PlannedProfile) -> Set<String> { Set(plan.tabs.tabs.compactMap { $0.url.map(Favorite.pageKey) }) }

    /// "Work", or as an import names it when that's taken: "Work (Arc)", "Work (Arc) 2".
    private static func isNamed(_ name: String, after space: String) -> Bool {
        name == space || name.hasPrefix("\(space) (\(ImportSource.arc.displayName))")
    }

    private static func repair(_ profile: Candidate, like planned: TabList) -> Change? {
        var list = profile.tabs
        var change = Change(profile: profile.id, tabs: list)
        // Each tab answers for one of Arc's: a page pinned twice there needs two here.
        var used = profile.owned
        let owned = Set(list.tabs.filter { profile.owned.contains($0.id) }.compactMap { $0.url.map(Favorite.pageKey) })
        let gone = profile.archived + profile.closed
        let newFolders = Set(planned.allFolders.map(\.name)).subtracting(list.allFolders.map(\.name))
        for wanted in planned.pinnedTabs {
            guard let page = wanted.url else { continue }
            let key = Favorite.pageKey(page)
            func isSame(_ tab: Tab) -> Bool { !used.contains(tab.id) && (tab.pinnedURL ?? tab.url).map(Favorite.pageKey) == key }
            func best(_ tabs: [Tab]) -> Tab? { tabs.first { isSame($0) && $0.folder == wanted.folder } ?? tabs.first(where: isSame) }
            if let open = best(list.tabs) {
                used.insert(open.id)
                guard !open.isPinned else { continue }
                list.pin(open.id, folder: open.folder ?? wanted.folder ?? "")
                change.pinned += 1
            } else if !owned.contains(key) {
                var back = best(gone) ?? wanted
                if gone.contains(where: { $0.id == back.id }) { change.reopened.insert(back.id) }
                used.insert(back.id)
                back.url = page
                back.pinnedURL = page
                back.folder = back.folder ?? wanted.folder
                back.lastActiveAt = wanted.lastActiveAt
                list.open(back, selecting: false)
                list.pin(back.id)
                change.restored += 1
            }
        }
        guard change.pinned + change.restored > 0 else { return nil }
        // Arc's folders come in collapsed, like in a new import; ones already here stay as they are.
        for folder in newFolders where list.folder(named: folder) != nil { list.setFolder(folder, collapsed: true) }
        change.tabs = list
        return change
    }
}
