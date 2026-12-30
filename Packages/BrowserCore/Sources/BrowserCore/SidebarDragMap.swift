import Foundation

/// A place on screen, from the sidebar's top left corner. BrowserCore has no CGRect.
public struct SidebarRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
}

/// Where the sidebar's groups are for what it shows now. Worked out, not measured: while rows
/// slide out of the way their measured places change on every frame, and a drop place read from
/// them would jump around under a still pointer.
public struct SidebarGeometry: Equatable, Sendable {
    /// The favorites' top left corner, and the width every group has.
    public var x: Double
    public var top: Double
    public var width: Double
    /// The favorites' height; 0 when there's nothing there (a private window).
    public var favoritesHeight: Double
    /// The part of the pinned tabs on screen.
    public var pinnedHeight: Double
    /// The part of the list below the line on screen.
    public var listHeight: Double
    /// How far each list is scrolled.
    public var pinnedOffset: Double
    public var listOffset: Double
    public var isRightToLeft: Bool

    public init(x: Double, top: Double, width: Double, favoritesHeight: Double, pinnedHeight: Double, listHeight: Double,
                pinnedOffset: Double = 0, listOffset: Double = 0, isRightToLeft: Bool = false) {
        self.x = x
        self.top = top
        self.width = width
        self.favoritesHeight = favoritesHeight
        self.pinnedHeight = pinnedHeight
        self.listHeight = listHeight
        self.pinnedOffset = pinnedOffset
        self.listOffset = listOffset
        self.isRightToLeft = isRightToLeft
    }

    public var pinnedTop: Double { top + (favoritesHeight > 0 ? favoritesHeight + SidebarMetrics.gap : 0) }
    private var lineTop: Double { pinnedTop + (pinnedHeight > 0 ? pinnedHeight + SidebarMetrics.rowSpacing : 0) }
    public var listTop: Double { lineTop + SidebarMetrics.lineHeight + SidebarMetrics.newTabHeight + 2 * SidebarMetrics.gap }

    /// The group at a height: halfway between two groups, it changes from one to the other. A
    /// group grows when the dragged tab enters it, always away from the pointer, so a still
    /// pointer never goes back and forth.
    func section(at y: Double) -> SidebarSection {
        if favoritesHeight > 0, y < pinnedTop - SidebarMetrics.gap / 2 { return .favorites }
        return y < (lineTop + listTop) / 2 ? .pinned : .tabs
    }

    /// `y` from the top of a list's rows, kept to the ones on screen when the list scrolls.
    /// `content` is the height its rows need without the dragged one.
    func rowY(_ y: Double, in section: SidebarSection, content: Double) -> Double {
        let isPinned = section == .pinned
        let (top, shown, offset) = isPinned ? (pinnedTop, pinnedHeight, pinnedOffset) : (listTop, listHeight, listOffset)
        let y = max(y - top, 0) + offset
        return offset + shown < content ? min(y, offset + shown) : y
    }

    public func tile(_ index: Int) -> SidebarRect {
        let columns = SidebarMetrics.columns
        let width = (width - SidebarMetrics.tileSpacing * Double(columns - 1)) / Double(columns)
        let column = isRightToLeft ? columns - 1 - index % columns : index % columns
        return SidebarRect(x: x + Double(column) * (width + SidebarMetrics.tileSpacing),
                           y: top + Double(index / columns) * (SidebarMetrics.tileHeight + SidebarMetrics.tileSpacing),
                           width: width, height: SidebarMetrics.tileHeight)
    }

    /// Where a tab's row or a favorite's tile is; nil when it has none, like in a collapsed folder.
    public func frame(of id: UUID, in content: SidebarContent) -> SidebarRect? {
        if let favorite = content.favorite(id) {
            return content.favorites.firstIndex { $0.id == favorite.id }.map(tile)
        }
        guard let tab = content.tabs.tab(id) else { return nil }
        let section: SidebarSection = tab.isPinned ? .pinned : .tabs
        guard let row = Self.row(of: id, in: content.layout(section).rows) else { return nil }
        let inset = SidebarMetrics.indent * Double(row.depth)
        let origin = section == .pinned ? pinnedTop - pinnedOffset : listTop - listOffset
        return SidebarRect(x: isRightToLeft ? x : x + inset, y: origin + row.top, width: width - inset, height: SidebarMetrics.rowHeight)
    }

    /// The top of a tab's row among some rows, and its depth.
    static func row(of id: Tab.ID, in rows: [SidebarRow]) -> (top: Double, depth: Int)? {
        var top = 0.0
        for row in rows {
            if case let .tab(tab, _, depth) = row, tab.id == id { return (top, depth) }
            top += SidebarMetrics.height(of: row) + SidebarMetrics.rowSpacing
        }
        return nil
    }
}

/// Where something dragged in the sidebar would land.
public enum SidebarLanding: Equatable, Sendable {
    /// Where it was: nothing changes.
    case home
    case place(SidebarPlace)
    /// In a collapsed folder, whose header lights up.
    case folder(SidebarPlace)
    /// Out of this sidebar: another profile or window takes it.
    case away

    public var place: SidebarPlace? {
        switch self {
        case .place(let place), .folder(let place): place
        case .home, .away: nil
        }
    }
}

/// Turns the pointer into a place, for one drag. Made when it starts, from the sidebar without
/// the thing dragged; nothing in it depends on where the gap is now, so places never flicker.
public struct SidebarDragMap: Sendable {
    public let id: UUID
    private let rest: SidebarContent
    private let pinned: [SidebarSlot]
    private let everyday: [SidebarSlot]
    private let pinnedHeight: Double
    private let everydayHeight: Double
    private let takesFavorite: Bool
    private let takesPin: Bool
    /// The middle of the row it came from, and how near it is still that place. Near enough when
    /// another place shares the gap (under a folder's last tab), so picking a tab up never moves
    /// it; the whole row when no slot stands for it, like the only tab of a folder.
    private var home: (section: SidebarSection, y: Double, reach: Double)?

    /// `allowsFavorites`: false in a private window. Nil when there's no such tab or favorite.
    public init?(dragging id: UUID, in content: SidebarContent, allowsFavorites: Bool = true) {
        guard content.favorite(id) != nil || content.tabs.tab(id) != nil else { return nil }
        self.id = id
        rest = content.removing(id)
        pinned = rest.slots(in: .pinned)
        everyday = rest.slots(in: .tabs)
        pinnedHeight = SidebarMetrics.height(of: rest.layout(.pinned).rows)
        everydayHeight = SidebarMetrics.height(of: rest.layout(.tabs).rows)
        takesFavorite = allowsFavorites && content.accepts(id, in: .favorites)
        takesPin = content.accepts(id, in: .pinned)
        guard content.favorite(id) == nil, let tab = content.tabs.tab(id) else { return }
        let section: SidebarSection = tab.isPinned ? .pinned : .tabs
        let before = content.layout(section)
        let hasSlot = (section == .pinned ? pinned : everyday).contains { slot in
            guard !slot.isIntoFolder, slot.place.folder == tab.folder else { return false }
            var moved = content
            return moved.place(id, at: slot.place) && moved.layout(section) == before
        }
        guard let row = SidebarGeometry.row(of: id, in: before.rows) else { return }
        home = (section, row.top + SidebarMetrics.rowHeight / 2, hasSlot ? SidebarMetrics.rowHeight / 4 : SidebarMetrics.rowHeight / 2)
    }

    /// The place for a pointer at (`x`, `y`) holding a row whose middle is at `rowY`, coming from
    /// `current`. `geometry` is where the groups are when the sidebar shows a landing. Making room can
    /// move a group's edge past the pointer, so it asks again until the place stays the same.
    public func landing(x: Double, y: Double, rowY: Double, from current: SidebarLanding, geometry: (SidebarLanding) -> SidebarGeometry) -> SidebarLanding {
        var landing = current
        for _ in 0..<4 {
            let next = self.landing(x: x, y: y, rowY: rowY, in: geometry(landing))
            if next == landing { break }
            landing = next
        }
        return landing
    }

    /// The place for a pointer at (`x`, `y`) holding a row whose middle is at `rowY`. `geometry` is
    /// the sidebar's as it shows now, with the gap.
    func landing(x: Double, y: Double, rowY: Double, in geometry: SidebarGeometry) -> SidebarLanding {
        var section = geometry.section(at: y)
        if section == .favorites, !takesFavorite { section = .pinned }
        if section == .pinned, !takesPin { section = .tabs }
        if section == .favorites { return .place(SidebarPlace(.favorites, before: favorite(atX: x, y: y, in: geometry))) }
        let y = geometry.rowY(rowY, in: section, content: section == .pinned ? pinnedHeight : everydayHeight)
        if let home, home.section == section, abs(home.y - y) <= home.reach { return .home }
        guard let slot = (section == .pinned ? pinned : everyday).min(by: { abs($0.anchor - y) < abs($1.anchor - y) }) else { return .home }
        return slot.isIntoFolder ? .folder(slot.place) : .place(slot.place)
    }

    /// The favorite the nearest tile place comes before; nil for the last one.
    private func favorite(atX x: Double, y: Double, in geometry: SidebarGeometry) -> Favorite.ID? {
        let favorites = rest.favorites
        let nearest = (0...favorites.count).min { a, b in
            let (a, b) = (geometry.tile(a), geometry.tile(b))
            return hypot(a.midX - x, a.midY - y) < hypot(b.midX - x, b.midY - y)
        }
        return nearest.flatMap { $0 < favorites.count ? favorites[$0].id : nil }
    }
}

extension SidebarContent {
    /// The sidebar with a drag's landing already done: what it shows while you drag.
    public func showing(_ landing: SidebarLanding, of id: UUID) -> SidebarContent {
        switch landing {
        case .home: return self
        case .folder, .away: return removing(id)
        case .place(let place):
            var content = self
            content.place(id, at: place)
            return content
        }
    }
}
