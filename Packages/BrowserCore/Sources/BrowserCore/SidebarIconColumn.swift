import Foundation

/// The sidebar as icons (`sidebar.showIcons`): one column with the favorites, the pinned tabs and
/// the others, a line between groups. Folders don't show; their tabs do. Worked out from the
/// content like the full sidebar's places, for the view and for dragging.
public struct SidebarIconColumn: Equatable, Sendable {
    public static let iconWidth = 38.0
    public static let iconHeight = 34.0
    public static let spacing = 4.0
    /// The line between two groups, with the room around it.
    public static let lineHeight = 5.0

    /// Favorites by their own id, then tabs, in the sidebar's order.
    public let favorites: [Favorite.ID]
    public let pinned: [Tab]
    public let tabs: [Tab]

    public init(_ content: SidebarContent) {
        let order = SidebarOrder(content)
        let byID = Dictionary(content.tabs.tabs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        favorites = content.favorites.map(\.id)
        pinned = order.pinned.compactMap { $0.tab.flatMap { byID[$0] } }
        tabs = order.everyday.compactMap { $0.tab.flatMap { byID[$0] } }
    }

    func ids(_ section: SidebarSection) -> [UUID] {
        switch section {
        case .favorites: favorites
        case .pinned: pinned.map(\.id)
        case .tabs: tabs.map(\.id)
        }
    }

    /// Whether a line is drawn above a group: it and one before it have something.
    public func hasLine(above section: SidebarSection) -> Bool {
        switch section {
        case .favorites: false
        case .pinned: !pinned.isEmpty && !favorites.isEmpty
        case .tabs: !tabs.isEmpty && !(pinned.isEmpty && favorites.isEmpty)
        }
    }

    /// Each group's top, whether or not it has icons.
    private var tops: [(section: SidebarSection, top: Double)] {
        var top = 0.0
        return SidebarSection.allCases.map { section in
            if hasLine(above: section) { top += Self.lineHeight + Self.spacing }
            defer { top += Double(ids(section).count) * (Self.iconHeight + Self.spacing) }
            return (section, top)
        }
    }

    /// The top of an icon, from the column's. A favorite goes by its id or its tab's.
    public func top(of id: UUID, in content: SidebarContent) -> Double? {
        let id = content.favorite(id)?.id ?? id
        for (section, top) in tops {
            if let index = ids(section).firstIndex(of: id) { return top + Double(index) * (Self.iconHeight + Self.spacing) }
        }
        return nil
    }

    /// Every place, top to bottom, by the middle of the icon it would show. Where groups meet there
    /// is one for each, a little apart: the end of one, any empty one between, the start of the next.
    var slots: [SidebarSlot] {
        var slots: [SidebarSlot] = []
        /// The places that share the gap between two groups.
        var meeting: [SidebarSlot] = []
        func flush() {
            let middle = meeting.reduce(0) { $0 + $1.anchor } / Double(max(meeting.count, 1))
            for (index, slot) in meeting.enumerated() {
                var slot = slot
                if meeting.count > 1 { slot.anchor = middle + (Double(index) - Double(meeting.count - 1) / 2) * Self.meetingStep }
                slots.append(slot)
            }
            meeting = []
        }
        for (section, top) in tops {
            let ids = ids(section)
            for index in 0...ids.count {
                let anchor = top + Double(index) * (Self.iconHeight + Self.spacing) + Self.iconHeight / 2
                let slot = SidebarSlot(place: place(in: section, at: index), anchor: anchor)
                if index == 0 || index == ids.count { meeting.append(slot) } else { slots.append(slot) }
                if index == 0, !ids.isEmpty { flush() }
            }
        }
        flush()
        return slots
    }

    private static let meetingStep = 12.0

    /// Between two tabs of a folder is in that folder; anywhere else, in the one both are in.
    private func place(in section: SidebarSection, at index: Int) -> SidebarPlace {
        let ids = ids(section)
        guard section != .favorites else { return SidebarPlace(section, before: index < ids.count ? ids[index] : nil) }
        let tabs = section == .pinned ? pinned : tabs
        guard index < tabs.count else { return SidebarPlace(section) }
        return SidebarPlace(section, folder: index > 0 ? Self.common(tabs[index - 1].folder, tabs[index].folder) : nil, before: tabs[index].id)
    }

    private static func common(_ first: String?, _ second: String?) -> String? {
        guard let first, let second else { return nil }
        return (TabFolder.ancestors(of: first) + [first]).last { TabFolder.isInside(second, $0) }
    }
}

/// Turns the pointer into a place on the sidebar as icons, for one drag.
public struct SidebarIconMap: Sendable {
    private let slots: [SidebarSlot]
    private var home: (y: Double, reach: Double)?

    /// Nil when there's no such tab or favorite. `allowsFavorites`: false in a private window.
    public init?(dragging id: UUID, in content: SidebarContent, allowsFavorites: Bool = true) {
        guard content.has(.tab(id)) else { return nil }
        slots = SidebarIconColumn(content.removing(id)).slots.filter { slot in
            content.accepts(id, in: slot.place.section) && (allowsFavorites || slot.place.section != .favorites)
        }
        let column = SidebarIconColumn(content)
        guard let top = column.top(of: id, in: content) else { return }
        let middle = top + SidebarIconColumn.iconHeight / 2
        let hasSlot = slots.contains { slot in
            guard abs(slot.anchor - middle) <= SidebarIconColumn.iconHeight else { return false }
            let moved = content.showing(.place(slot.place), of: .tab(id))
            return moved.favorites == content.favorites && SidebarIconColumn(moved) == column
        }
        home = (middle, hasSlot ? 4 : SidebarIconColumn.iconHeight / 2)
    }

    /// The place for an icon held with its middle at `y`, from the column's top. `shown` is the part on screen.
    public func landing(y: Double, shown: ClosedRange<Double>) -> SidebarLanding {
        let y = min(max(y, shown.lowerBound), shown.upperBound)
        if let home, abs(home.y - y) <= home.reach { return .home }
        guard let slot = slots.min(by: { abs($0.anchor - y) < abs($1.anchor - y) }) else { return .home }
        return .place(slot.place)
    }
}
