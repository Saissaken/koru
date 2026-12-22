import Foundation

/// How long a tab can go unused before it closes by itself into the Archive.
public enum ArchiveAfter: String, Codable, Sendable, CaseIterable {
    case never
    case twelveHours = "12h"
    case day = "1d"
    case week = "1w"

    /// Idle time before a tab is archived; nil never archives.
    public var interval: TimeInterval? {
        switch self {
        case .never: nil
        case .twelveHours: 12 * 3600
        case .day: 24 * 3600
        case .week: 7 * 24 * 3600
        }
    }

    /// Reads the `after` argument: `never`, `12h`, `1d` or `1w`, ignoring case.
    public init?(argument: String) {
        let key = argument.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = Self.allCases.first(where: { $0.rawValue == key }) else { return nil }
        self = match
    }
}

/// A tab that closed into the Archive: what it was and where it sat, so it can come back.
public struct ArchivedTab: Codable, Sendable, Equatable, Identifiable {
    public var tab: Tab
    public var archivedAt: Date
    /// Its place in the list when it was archived, and the tab right above it.
    public var index: Int
    public var previousID: Tab.ID?

    public var id: Tab.ID { tab.id }

    public init(tab: Tab, archivedAt: Date, index: Int = 0, previousID: Tab.ID? = nil) {
        self.tab = tab
        self.archivedAt = archivedAt
        self.index = index
        self.previousID = previousID
    }

    /// As a closed tab, so `TabList.restore` puts it back where it was.
    public var closedTab: ClosedTab { ClosedTab(tab: tab, index: index, previousID: previousID) }
}

/// A profile's archived tabs, latest first. Kept for `keptDays` days, at most `maxCount`.
public struct TabArchive: Codable, Sendable, Equatable {
    public static let keptDays = 30
    public static let maxCount = 500

    public private(set) var tabs: [ArchivedTab] = []

    public init(tabs: [ArchivedTab] = []) {
        self.tabs = tabs.sorted { $0.archivedAt > $1.archivedAt }
    }

    public var isEmpty: Bool { tabs.isEmpty }

    public func contains(_ id: Tab.ID) -> Bool { tabs.contains { $0.id == id } }

    /// Adds a closed tab on top. An older archived copy of the same page goes, so a page shows once.
    public mutating func add(_ closed: ClosedTab, at date: Date = Date()) {
        if let url = closed.tab.url { tabs.removeAll { $0.tab.url == url } }
        tabs.removeAll { $0.id == closed.tab.id }
        tabs.insert(ArchivedTab(tab: closed.tab, archivedAt: date, index: closed.index, previousID: closed.previousID), at: 0)
        if tabs.count > Self.maxCount { tabs.removeLast(tabs.count - Self.maxCount) }
    }

    /// Takes a tab out, to open it again.
    @discardableResult
    public mutating func remove(_ id: Tab.ID) -> ArchivedTab? {
        guard let i = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        return tabs.remove(at: i)
    }

    /// Forgets tabs archived more than `keptDays` ago. True if any went.
    @discardableResult
    public mutating func prune(now: Date = Date()) -> Bool {
        let cutoff = now.addingTimeInterval(-Double(Self.keptDays) * 24 * 3600)
        let count = tabs.count
        tabs.removeAll { $0.archivedAt < cutoff }
        return tabs.count != count
    }

    /// The tabs unused long enough to archive, in tab order. Tabs on screen and `protected` ones
    /// (favorites' own tabs, tabs playing sound, agents' tabs) stay, and so do pinned tabs.
    public static func tabsToArchive(in list: TabList, after: ArchiveAfter, protected: Set<Tab.ID> = [], now: Date = Date()) -> [Tab.ID] {
        guard let interval = after.interval else { return [] }
        let cutoff = now.addingTimeInterval(-interval)
        let onScreen = list.visibleInEveryWindow
        return list.tabs
            .filter { $0.lastActiveAt < cutoff && !$0.isPinned && !onScreen.contains($0.id) && !protected.contains($0.id) }
            .map(\.id)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(tabs: (try? c.decodeIfPresent([ArchivedTab].self, forKey: .tabs)) ?? [])
    }
}
