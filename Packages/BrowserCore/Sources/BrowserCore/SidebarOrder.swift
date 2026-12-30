import Foundation

/// Something that can be dragged in the sidebar.
public enum SidebarMovable: Hashable, Sendable {
    /// A tab, or a favorite by its own id.
    case tab(UUID)
    /// A folder, with everything in it.
    case folder(String)
}

/// The sidebar's rows below the favorites as two flat lists, every folder open. Something moves by
/// taking its rows out and putting them back elsewhere, so nothing else can change places.
struct SidebarOrder {
    enum Row: Equatable {
        case folder(String)
        case tab(Tab.ID, in: String?)

        /// The folder it's right inside.
        var parent: String? {
            switch self {
            case .folder(let name): TabFolder.parent(of: name)
            case .tab(_, let folder): folder
            }
        }

        /// Whether it's folder `name` or anything in it.
        func isInside(_ name: String) -> Bool {
            switch self {
            case .folder(let own): TabFolder.isInside(own, name)
            case .tab(_, let folder): folder.map { TabFolder.isInside($0, name) } ?? false
            }
        }

        var tab: Tab.ID? {
            if case .tab(let id, _) = self { id } else { nil }
        }

        var folder: String? {
            if case .folder(let name) = self { name } else { nil }
        }
    }

    private(set) var pinned: [Row]
    private(set) var everyday: [Row]
    /// What a folder that moved to another one was called.
    private var renamed: (from: String, to: String)?

    init(_ content: SidebarContent) {
        var open = content
        open.lifted = nil
        open.tabs.folders = content.tabs.allFolders.map { folder in
            var folder = folder
            folder.isCollapsed = false
            return folder
        }
        let rows = { (section: SidebarSection) in
            open.layout(section).rows.map { row -> Row in
                switch row {
                case .folder(let header): .folder(header.folder.name)
                case .tab(let tab, _, _): .tab(tab.id, in: tab.folder)
                }
            }
        }
        pinned = rows(.pinned)
        everyday = rows(.tabs)
    }

    /// Takes a tab's row out, or a folder's with all of its own. A folder it leaves empty stays where it was.
    mutating func remove(_ item: SidebarMovable) {
        let isGone = { (row: Row) in
            switch item {
            case .tab(let id): row.tab == id
            case .folder(let name): row.isInside(name)
            }
        }
        pinned.removeAll(where: isGone)
        everyday.removeAll(where: isGone)
    }

    mutating func move(_ item: SidebarMovable, to place: SidebarPlace) {
        let block = rows(of: item, at: place)
        remove(item)
        if place.section == .pinned {
            Self.insert(block, at: place, in: &pinned)
        } else {
            Self.insert(block, at: place, in: &everyday)
        }
        // A folder shows once when only one side of the line has its tabs.
        let isEmptyCopy = { (row: Row, side: [Row], other: [Row]) in
            guard let name = row.folder, other.contains(row) else { return false }
            return !side.contains { $0.tab != nil && $0.isInside(name) }
        }
        if place.section == .pinned {
            everyday = everyday.filter { !isEmptyCopy($0, everyday, pinned) }
        } else {
            pinned = pinned.filter { !isEmptyCopy($0, pinned, everyday) }
        }
    }

    private mutating func rows(of item: SidebarMovable, at place: SidebarPlace) -> [Row] {
        switch item {
        case .tab(let id): return [.tab(id, in: place.folder)]
        case .folder(let name):
            let new = place.name(of: name)
            renamed = (name, new)
            var known = Set<String>()
            return (pinned + everyday).filter { $0.isInside(name) }.compactMap { row in
                switch row {
                case .folder(let inner):
                    known.insert(inner).inserted ? .folder(TabList.renamed(inner, from: name, to: new) ?? inner) : nil
                case let .tab(id, folder): .tab(id, in: folder.flatMap { TabList.renamed($0, from: name, to: new) })
                }
            }
        }
    }

    private static func insert(_ block: [Row], at place: SidebarPlace, in rows: inout [Row]) {
        if let index = index(before: place, in: rows) {
            rows.insert(contentsOf: block, at: index)
            return
        }
        guard let folder = place.folder else {
            rows += block
            return
        }
        // Last in its folder, made if this side of the line hasn't got it.
        for name in TabFolder.ancestors(of: folder) + [folder] where !rows.contains(.folder(name)) {
            let end = TabFolder.parent(of: name).flatMap { parent in rows.lastIndex { $0.isInside(parent) } }
            rows.insert(.folder(name), at: end.map { $0 + 1 } ?? rows.endIndex)
        }
        let last = rows.lastIndex { $0.isInside(folder) } ?? rows.endIndex - 1
        rows.insert(contentsOf: block, at: last + 1)
    }

    /// The row the place is right above: the one named or, when that's deeper, the folder of the
    /// place's level it's in.
    private static func index(before place: SidebarPlace, in rows: [Row]) -> Int? {
        let named: Int? = if let folder = place.beforeFolder {
            rows.firstIndex(of: .folder(folder))
        } else {
            place.before.flatMap { id in rows.firstIndex { $0.tab == id } }
        }
        guard let named else { return nil }
        guard rows[named].parent != place.folder else { return named }
        guard let inner = rows[named].parent else { return nil }
        guard let level = place.folder else { return rows.firstIndex(of: .folder(TabFolder.root(of: inner))) }
        guard inner.hasPrefix(level + TabFolder.separator) else { return nil }
        return rows.firstIndex(of: .folder(TabFolder.child(of: level, toward: inner)))
    }

    // MARK: Back to the tabs

    /// Puts the tabs in this order, each in its folder and on its side of the line. Tabs that have
    /// no row (a favorite's own) keep their place.
    func apply(to tabs: inout TabList) {
        var byID = Dictionary(tabs.tabs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var ordered: [Tab] = []
        for (rows, isPinned) in [(pinned, true), (everyday, false)] {
            for case let .tab(id, folder) in rows {
                guard var tab = byID.removeValue(forKey: id) else { continue }
                tab.folder = folder
                tab.pinnedURL = isPinned ? tab.pinnedURL ?? tab.url : nil
                ordered.append(tab)
            }
        }
        var next = ordered.makeIterator()
        let folders = folders(from: tabs)
        tabs.rearrange(tabs.tabs.compactMap { byID[$0.id] ?? next.next() })
        tabs.folders = folders
    }

    private func folders(from tabs: TabList) -> [TabFolder] {
        var saved: [String: TabFolder] = [:]
        var names: [String] = []
        for var folder in tabs.allFolders {
            if let renamed, let name = TabList.renamed(folder.name, from: renamed.from, to: renamed.to) { folder.name = name }
            saved[folder.name] = folder
            names.append(folder.name)
        }
        let spots = Self.spots(in: pinned, isPinned: true).merging(Self.spots(in: everyday, isPinned: false)) { first, _ in first }
        let filled = Set((pinned + everyday).compactMap { $0.tab == nil ? nil : $0.parent }.flatMap { TabFolder.ancestors(of: $0) + [$0] })
        var known = Set<String>()
        return ((pinned + everyday).compactMap(\.folder) + names).filter { known.insert($0).inserted }.map { name in
            var folder = saved[name] ?? TabFolder(name: name)
            folder.spot = filled.contains(name) ? nil : spots[name]
            return folder
        }
    }

    /// Where each folder is, by the next tab of its level: an empty one has no tab to say it.
    private static func spots(in rows: [Row], isPinned: Bool) -> [String: TabFolder.Spot] {
        var spots: [String: TabFolder.Spot] = [:]
        // From the bottom up, the nearest tab below each row.
        var next: (id: Tab.ID, folder: String?)?
        for row in rows.reversed() {
            switch row {
            case let .tab(id, folder): next = (id, folder)
            case .folder(let name):
                let level = TabFolder.parent(of: name)
                let isSameLevel = level.map { level in next?.folder.map { TabFolder.isInside($0, level) } ?? false } ?? true
                spots[name] = TabFolder.Spot(isPinned: isPinned, before: isSameLevel ? next?.id : nil)
            }
        }
        return spots
    }
}
