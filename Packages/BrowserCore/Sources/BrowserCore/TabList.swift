import Foundation

/// A profile's ordered tabs and which one is selected.
/// Value type with pure mutations, so every rule here is unit tested.
public struct TabList: Codable, Sendable, Equatable {
    public private(set) var tabs: [Tab]
    /// What the window in front shows of these tabs: its selected tab, split and recently used
    /// tabs. Other windows on the profile keep their own in `otherWindows` (AR-08,
    /// `WindowSelection.swift`).
    var current = WindowSelection(window: 0)
    var otherWindows: [WindowSelection] = []
    public private(set) var selectedID: Tab.ID? {
        get { current.selectedID }
        set { current.selectedID = newValue }
    }
    /// Two to four tabs shown side by side. On screen whenever one of them is selected.
    public private(set) var split: TabSplit? {
        get { current.split }
        set { current.split = newValue }
    }
    /// The sidebar's folders in order, with whether each is collapsed. A folder a tab names but
    /// this list doesn't (an older save, an import) is shown too, open (`TabFolders.swift`).
    public internal(set) var folders: [TabFolder] = []
    /// A tab opened in front from the selected one. Closing it before using another tab goes
    /// back to the tab that opened it, like Chrome and Firefox. Not saved.
    var returnTarget: (child: Tab.ID, opener: Tab.ID)?
    /// Tabs from the most recently selected, for ⌃Tab. Closed tabs drop out.
    private var recentIDs: [Tab.ID] {
        get { current.recentIDs }
        set { current.recentIDs = newValue }
    }
    /// Tabs and folders the saved file had but this version couldn't read, so the caller can keep
    /// a copy of that file before saving over it. Not saved, not compared.
    public private(set) var unreadableOnLoad = 0

    private enum CodingKeys: String, CodingKey { case tabs, windows, folders }

    public static func == (lhs: TabList, rhs: TabList) -> Bool {
        lhs.tabs == rhs.tabs && lhs.current == rhs.current && lhs.otherWindows == rhs.otherWindows
            && lhs.folders == rhs.folders
            && lhs.returnTarget?.child == rhs.returnTarget?.child && lhs.returnTarget?.opener == rhs.returnTarget?.opener
    }

    public init(tabs: [Tab] = [], selectedID: Tab.ID? = nil) {
        self.tabs = tabs
        self.selectedID = selectedID
        normalizeSelection()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // One tab that can't be read is dropped, never the whole session.
        let savedTabs = try container.decodeIfPresent(LossyArray<Tab>.self, forKey: .tabs)
        tabs = savedTabs?.elements ?? []
        // Each window's selection (version 2). A backup made before keeps one, at the top level.
        if let windows = try? container.decodeIfPresent([WindowSelection].self, forKey: .windows), let first = windows.first {
            var seen: Set<Int> = []
            let distinct = windows.filter { seen.insert($0.window).inserted }
            let active = distinct.first { $0.window == 0 } ?? first
            current = active
            otherWindows = distinct.filter { $0.window != active.window }
        } else {
            current = try WindowSelection(from: decoder)
        }
        let savedFolders = try container.decodeIfPresent(LossyArray<TabFolder>.self, forKey: .folders)
        folders = savedFolders?.elements ?? []
        unreadableOnLoad = (savedTabs?.skipped ?? 0) + (savedFolders?.skipped ?? 0)
        let open = Set(tabs.map(\.id))
        // A window saved with nothing selected shows the person's first tab, never an agent's:
        // agents never change what the person sees, not even on relaunch.
        let first = tabs.first { !$0.isAgents }?.id
        updateEveryWindow { window in
            if let id = window.selectedID, !open.contains(id) { window.selectedID = nil }
            if window.selectedID == nil { window.selectedID = first }
            // A split that no longer makes sense is dropped, not the whole list.
            if let split = window.split, split.ids.contains(where: { !open.contains($0) }) { window.split = nil }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(tabs, forKey: .tabs)
        try container.encode(([current] + otherWindows).sorted { $0.window < $1.window }, forKey: .windows)
        try container.encode(folders, forKey: .folders)
    }

    public var isEmpty: Bool { tabs.isEmpty }
    public var selected: Tab? { selectedID.flatMap(tab(_:)) }

    public func tab(_ id: Tab.ID) -> Tab? { tabs.first { $0.id == id } }
    public func index(of id: Tab.ID) -> Int? { tabs.firstIndex { $0.id == id } }

    /// Inserts a tab right after `anchor` (like a link opened from a page), or at the end.
    @discardableResult
    public mutating func open(_ tab: Tab, after anchor: Tab.ID? = nil, selecting: Bool = true, at date: Date = Date()) -> Tab.ID {
        let position = anchor.flatMap(index(of:)).map { $0 + 1 } ?? tabs.endIndex
        tabs.insert(tab, at: position)
        if selecting || selectedID == nil { select(tab.id, at: date) }
        return tab.id
    }

    /// Opens an agent's tab in the background. Never selected, even when the window shows no tab:
    /// agents never change what the person sees (only Follow mode selects their tabs).
    @discardableResult
    public mutating func openForAgent(_ tab: Tab, after anchor: Tab.ID? = nil) -> Tab.ID {
        let position = anchor.flatMap(index(of:)).map { $0 + 1 } ?? tabs.endIndex
        var tab = tab
        tab.openedByAgent = true
        tabs.insert(tab, at: position)
        return tab.id
    }

    /// Opens a tab from a link in `opener`'s page. Several links from one page keep the order
    /// they were opened in, right below it: 1, 2, 3, not 3, 2, 1.
    @discardableResult
    public mutating func open(_ tab: Tab, openedBy opener: Tab.ID, selecting: Bool = true, at date: Date = Date()) -> Tab.ID {
        guard let anchor = index(of: opener) else { return open(tab, selecting: selecting, at: date) }
        var tab = tab
        tab.openerID = opener
        // A page in an agent's tab opened it: the agent's too.
        if tabs[anchor].isAgents { tab.openedByAgent = true }
        var position = anchor + 1
        while position < tabs.endIndex, tabs[position].openerID == opener { position += 1 }
        let wasSelected = selectedID == opener
        tabs.insert(tab, at: position)
        if selecting || (selectedID == nil && !tab.isAgents) { select(tab.id, at: date) }
        if selecting, wasSelected { returnTarget = (tab.id, opener) }
        return tab.id
    }

    /// Puts a closed tab back where it was: after the tab that was above it, or at its old position.
    @discardableResult
    public mutating func restore(_ closed: ClosedTab, at date: Date = Date()) -> Tab.ID {
        let position = closed.previousID.flatMap(index(of:)).map { $0 + 1 } ?? min(max(closed.index, 0), tabs.endIndex)
        tabs.insert(closed.tab, at: position)
        select(closed.tab.id, at: date)
        return closed.tab.id
    }

    public mutating func select(_ id: Tab.ID, at date: Date = Date()) {
        guard let i = index(of: id) else { return }
        if returnTarget?.child != id { returnTarget = nil }
        selectedID = id
        tabs[i].lastActiveAt = date
        recentIDs.removeAll { $0 == id }
        recentIDs.insert(id, at: 0)
    }

    /// Every tab from the most recently used: the selected one, the ones selected before it,
    /// then tabs never selected (opened in the background), newest first.
    public var recentlyUsedIDs: [Tab.ID] {
        var result = selectedID.map { [$0] } ?? []
        let open = Set(tabs.map(\.id))
        var placed = Set(result)
        for id in recentIDs where open.contains(id) && !placed.contains(id) {
            placed.insert(id)
            result.append(id)
        }
        let rest = tabs.filter { !placed.contains($0.id) }.sorted { $0.lastActiveAt > $1.lastActiveAt }
        return result + rest.map(\.id)
    }

    /// Selects the tab `offset` positions away in `order` (default: every tab), wrapping around
    /// (⌥⌘↓ / ⌥⌘↑). When the selected tab isn't in `order`, goes to its first or last tab.
    public mutating func selectAdjacent(offset: Int, in order: [Tab.ID]? = nil, at date: Date = Date()) {
        let ids = order ?? tabs.map(\.id)
        guard !ids.isEmpty else { return }
        let count = ids.count
        let next: Int
        if let current = selectedID.flatMap({ ids.firstIndex(of: $0) }) {
            next = ((current + offset) % count + count) % count
        } else {
            next = offset > 0 ? 0 : count - 1
        }
        select(ids[next], at: date)
    }

    /// Selects by 0-based position in `order` (default: every tab). Like Safari and Chrome, ⌘9 means "last tab".
    public mutating func select(position: Int, in order: [Tab.ID]? = nil, at date: Date = Date()) {
        let ids = order ?? tabs.map(\.id)
        guard !ids.isEmpty else { return }
        let i = position >= 8 ? ids.count - 1 : position
        guard ids.indices.contains(i) else { return }
        select(ids[i], at: date)
    }

    /// Removes a tab. If it was selected, the tab that opened it gets selected when you went
    /// straight from that tab to this one; otherwise the most recently used remaining tab.
    @discardableResult
    public mutating func close(_ id: Tab.ID, at date: Date = Date()) -> Tab? {
        guard let i = index(of: id) else { return nil }
        let removed = tabs.remove(at: i)
        keepSpots(before: removed, at: i)
        updateEveryWindow { window in
            window.recentIDs.removeAll { $0 == id }
            if window.split?.contains(id) == true { window.split = window.split?.removing(id) }
        }
        for index in otherWindows.indices where otherWindows[index].selectedID == id {
            otherWindows[index].selectedID = otherWindows[index].recentIDs.first ?? tabs.max { $0.lastActiveAt < $1.lastActiveAt }?.id
        }
        if selectedID == id {
            if let target = returnTarget, target.child == id, tab(target.opener) != nil {
                select(target.opener, at: date)
            } else {
                selectedID = tabs.max { $0.lastActiveAt < $1.lastActiveAt }?.id
            }
        }
        if returnTarget?.child == id || returnTarget?.opener == id { returnTarget = nil }
        return removed
    }

    /// Removes a tab and remembers where it was, for ⌘⇧T.
    public mutating func closeRemembering(_ id: Tab.ID, at date: Date = Date()) -> ClosedTab? {
        guard let i = index(of: id) else { return nil }
        let previousID = i > 0 ? tabs[i - 1].id : nil
        return close(id, at: date).map { ClosedTab(tab: $0, index: i, previousID: previousID) }
    }

    /// Adds a sleeping tab at the end, without selecting it.
    mutating func append(_ tab: Tab) { tabs.append(tab) }

    /// The list as the sidebar shows it without a tab that's being dragged away. Not a close: the
    /// selection stays, and it's never saved.
    func removing(_ id: Tab.ID) -> TabList {
        var rest = self
        rest.tabs.removeAll { $0.id == id }
        return rest
    }

    /// The same tabs in another order, changed on the way (`SidebarOrder`).
    mutating func rearrange(_ arranged: [Tab]) { tabs = arranged }

    public mutating func move(_ id: Tab.ID, to destination: Int) {
        guard let from = index(of: id) else { return }
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: min(max(destination, 0), tabs.endIndex))
    }

    /// Moves a tab right before another one, or to the end. Lets the sidebar reorder the tabs it
    /// shows without knowing where hidden ones (a favorite's own tab) sit.
    public mutating func move(_ id: Tab.ID, before other: Tab.ID?) {
        guard id != other, let from = index(of: id) else { return }
        let tab = tabs.remove(at: from)
        let to = other.flatMap(index(of:)) ?? tabs.endIndex
        tabs.insert(tab, at: to)
    }

    public mutating func update(_ id: Tab.ID, _ change: (inout Tab) -> Void) {
        guard let i = index(of: id) else { return }
        change(&tabs[i])
    }

    /// The list with the pages' live titles in place of the tabs' own, for saving and for whatever
    /// reads titles outside the sidebar. Empty titles and unknown tabs are skipped.
    public func withTitles(_ titles: [Tab.ID: String]) -> TabList {
        var list = self
        for (id, title) in titles where !title.isEmpty {
            list.update(id) { $0.title = title }
        }
        return list
    }

    // MARK: Split view

    /// The split on screen: the one holding the selected tab.
    public var visibleSplit: TabSplit? {
        guard let split, let selectedID, split.contains(selectedID) else { return nil }
        return split
    }

    /// The tabs on screen, left to right: one, or two to four in a split.
    public var visibleIDs: [Tab.ID] {
        if let visibleSplit { return visibleSplit.ids }
        return selectedID.map { [$0] } ?? []
    }

    /// The tab to put beside the selected one when none is named: the one used most recently.
    public var splitCandidate: Tab.ID? {
        let shown = Set(visibleIDs)
        return tabs.filter { !shown.contains($0.id) }.max { $0.lastActiveAt < $1.lastActiveAt }?.id
    }

    /// Shows the selected tab on the left and `other` on the right. Replaces any earlier split.
    /// Returns false when there is no second tab.
    @discardableResult
    public mutating func openSplit(with other: Tab.ID? = nil, fraction: Double = 0.5, at date: Date = Date()) -> Bool {
        guard let selectedID else { return false }
        let other = other ?? tabs.filter { $0.id != selectedID }.max { $0.lastActiveAt < $1.lastActiveAt }?.id
        guard let other, other != selectedID, let i = index(of: other) else { return false }
        split = TabSplit(leading: selectedID, trailing: other, fraction: fraction)
        tabs[i].lastActiveAt = date
        return true
    }

    /// Adds `other` (default: the tab used last that isn't on screen) to the split on screen, at
    /// `position` (0 is the left edge; default: the right). Without a split on screen, starts one
    /// with the selected tab. False when the split already has four tabs or there is no such tab.
    @discardableResult
    public mutating func addToSplit(_ other: Tab.ID? = nil, position: Int? = nil, at date: Date = Date()) -> Bool {
        guard let selectedID, let other = other ?? splitCandidate, other != selectedID, let i = index(of: other) else { return false }
        if var current = visibleSplit {
            guard current.insert(other, at: position) else { return false }
            split = current
        } else {
            let ids = position == 0 ? [other, selectedID] : [selectedID, other]
            split = TabSplit(ids: ids)
        }
        tabs[i].lastActiveAt = date
        return true
    }

    /// Opens `tab` right after the selected tab, without selecting it, and shows it beside the
    /// selected tab: next to it in the split on screen, or in a new split of the two. Nil, and
    /// nothing opens, when no tab is selected or the split on screen already has four tabs.
    @discardableResult
    public mutating func openBeside(_ tab: Tab, at date: Date = Date()) -> Tab.ID? {
        guard let selectedID, visibleSplit?.isFull != true else { return nil }
        let id = open(tab, openedBy: selectedID, selecting: false, at: date)
        addToSplit(id, position: visibleSplit?.index(of: selectedID).map { $0 + 1 }, at: date)
        return id
    }

    /// Turns synced scrolling of the split on screen on or off; nil switches it. Answers whether
    /// it's on now, or nil when no split is on screen.
    @discardableResult
    public mutating func setSplitScrollSync(_ on: Bool? = nil) -> Bool? {
        guard visibleSplit != nil else { return nil }
        let syncs = on ?? !(split?.syncsScroll ?? false)
        split?.syncsScroll = syncs
        return syncs
    }

    /// Ends the split; the selected tab fills the page again.
    public mutating func closeSplit() { split = nil }

    /// Shows the split's tabs in the opposite order.
    public mutating func swapSplit() {
        split = split?.reversed()
    }

    /// Moves the first divider. `fraction` is the left tab's share of the width.
    public mutating func resizeSplit(to fraction: Double) {
        split?.moveDivider(1, to: fraction)
    }

    /// Moves divider `divider` (1 is between the first two tabs) to `position` across the page,
    /// 0 to 1. False when the split has no such divider.
    @discardableResult
    public mutating func resizeSplit(divider: Int, to position: Double) -> Bool {
        split?.moveDivider(divider, to: position) ?? false
    }

    /// Every tab of the split the same width.
    public mutating func equalizeSplit() { split?.equalize() }

    private mutating func normalizeSelection() {
        if let id = selectedID, tab(id) != nil { return }
        selectedID = tabs.first?.id
    }
}

/// A closed tab and where it sat, so reopening puts it back in place.
public struct ClosedTab: Codable, Sendable, Equatable {
    public var tab: Tab
    public var index: Int
    /// The tab right above it when it closed.
    public var previousID: Tab.ID?

    public init(tab: Tab, index: Int, previousID: Tab.ID?) {
        self.tab = tab
        self.index = index
        self.previousID = previousID
    }
}
