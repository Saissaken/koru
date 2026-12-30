import Foundation

/// A place between two rows of the sidebar where something dragged can land.
public struct SidebarSlot: Equatable, Sendable {
    public var place: SidebarPlace
    /// Where the middle of the dragged row is closest to this place, from the top of the rows.
    public var anchor: Double
    /// Inside a collapsed folder: its header lights up, since there's no row to show.
    public var isIntoFolder = false
}

/// The measures of the sidebar's rows and tiles, one for the views and the drag.
public enum SidebarMetrics {
    public static let rowHeight = 32.0
    public static let headerHeight = 28.0
    public static let rowSpacing = 2.0
    /// How far each folder level is indented.
    public static let indent = 10.0
    public static let tileHeight = 44.0
    public static let tileSpacing = 8.0
    public static let columns = 4
    /// The dashed tile shown until there's a favorite.
    public static let hintHeight = 36.0
    /// The line under the pinned tabs, with the room around it.
    public static let lineHeight = 16.0
    public static let newTabHeight = 32.0
    /// Between the favorites, the pinned tabs, New Tab and the tabs.
    public static let gap = 10.0

    public static func height(of row: SidebarRow) -> Double {
        if case .folder = row { headerHeight } else { rowHeight }
    }

    /// What some rows need, with the space between them.
    public static func height(of rows: [SidebarRow]) -> Double {
        rows.reduce(rows.isEmpty ? 0 : -rowSpacing) { $0 + height(of: $1) + rowSpacing }
    }

    /// What a grid of `count` tiles needs.
    public static func gridHeight(_ count: Int) -> Double {
        let lines = Double((count + columns - 1) / columns)
        return max(0, lines * (tileHeight + tileSpacing) - tileSpacing)
    }
}

extension SidebarContent {
    /// Every place in a section, top to bottom, for something that isn't in it (`removing(_:)`).
    ///
    /// There's one between any two rows. Under a folder's last tab there are more, one a level: the
    /// folder first and, a little lower, out of it. A collapsed folder also takes drops on its header.
    public func slots(in section: SidebarSection) -> [SidebarSlot] {
        let rows = layout(section).rows
        let map = FolderRows(rows: rows, tabs: listed.filter { $0.isPinned == (section == .pinned) })
        // The gap above each row, and the one under the last. A collapsed header shares its height
        // with the gap above it: the header takes drops too.
        var top = 0.0
        let gaps = (rows.map(Optional.some) + [nil]).map { row -> (top: Double, anchor: Double, collapsed: String?) in
            defer { top += (row.map(SidebarMetrics.height(of:)) ?? SidebarMetrics.rowHeight) + SidebarMetrics.rowSpacing }
            let collapsed = row.flatMap(map.collapsedName(of:))
            return (top, collapsed == nil ? top + SidebarMetrics.rowHeight / 2 : top, collapsed)
        }
        var slots: [SidebarSlot] = []
        for (index, gap) in gaps.enumerated() {
            let places = map.places(above: index, in: section)
            let header = gap.collapsed.map { name in
                SidebarSlot(place: SidebarPlace(section, folder: name), anchor: gap.top + SidebarMetrics.rowHeight / 2, isIntoFolder: true)
            }
            let end = header?.anchor ?? (index + 1 < gaps.count ? gaps[index + 1].anchor : gap.anchor + SidebarMetrics.rowHeight)
            slots += places.enumerated().map { step, place in
                SidebarSlot(place: place, anchor: gap.anchor + (end - gap.anchor) * Double(step) / Double(places.count))
            }
            if let header { slots.append(header) }
        }
        return slots
    }
}

/// Which folders the gaps between a section's rows belong to.
private struct FolderRows {
    let rows: [SidebarRow]
    private let collapsed: Set<String>
    /// The first tab, in stored order, of each folder and the folders inside it.
    private var firstTab: [String: Tab.ID] = [:]

    init(rows: [SidebarRow], tabs: [Tab]) {
        self.rows = rows
        collapsed = Set(rows.compactMap { row in
            guard case .folder(let header) = row, header.folder.isCollapsed else { return nil }
            return header.folder.name
        })
        for tab in tabs {
            guard let folder = tab.folder else { continue }
            for name in TabFolder.ancestors(of: folder) + [folder] where firstTab[name] == nil { firstTab[name] = tab.id }
        }
    }

    func collapsedName(of row: SidebarRow) -> String? {
        guard case .folder(let header) = row, header.folder.isCollapsed else { return nil }
        return header.folder.name
    }

    /// The places in the gap above row `index`, from the deepest folder out.
    func places(above index: Int, in section: SidebarSection) -> [SidebarPlace] {
        let next = index < rows.count ? rows[index] : nil
        // Between a collapsed folder and its tab on screen: the folder's own business.
        if let next, hiddenFolder(of: next) != nil { return [] }
        let outermost = next.flatMap(folder(around:))
        var (level, left) = index > 0 ? inside(rows[index - 1]) : (nil, nil)
        var places: [SidebarPlace] = []
        while true {
            let isLast = level == outermost
            // An empty folder is drawn after every tab of its level, so nothing can go below it.
            if left.map({ firstTab[$0] != nil }) ?? true {
                places.append(SidebarPlace(section, folder: level, before: isLast ? next.flatMap(firstTab(of:)) : nil))
            }
            guard !isLast, let current = level else { return places }
            left = current
            level = TabFolder.parent(of: current)
        }
    }

    /// The folder right under a row, and the one a drop there leaves behind, if any.
    private func inside(_ row: SidebarRow) -> (level: String?, left: String?) {
        if let hidden = collapsedName(of: row) ?? hiddenFolder(of: row) { return (TabFolder.parent(of: hidden), hidden) }
        switch row {
        case .folder(let header): return (header.folder.name, nil)
        case .tab(let tab, _, _): return (tab.folder, nil)
        }
    }

    private func folder(around row: SidebarRow) -> String? {
        switch row {
        case .folder(let header): TabFolder.parent(of: header.folder.name)
        case .tab(let tab, _, _): tab.folder
        }
    }

    private func firstTab(of row: SidebarRow) -> Tab.ID? {
        switch row {
        case .folder(let header): firstTab[header.folder.name]
        case .tab(let tab, _, _): tab.id
        }
    }

    /// The outermost collapsed folder a tab's row shows in spite of (the selected tab's).
    private func hiddenFolder(of row: SidebarRow) -> String? {
        guard !collapsed.isEmpty, case .tab(let tab, _, _) = row, let folder = tab.folder else { return nil }
        return (TabFolder.ancestors(of: folder) + [folder]).first { collapsed.contains($0) }
    }
}
