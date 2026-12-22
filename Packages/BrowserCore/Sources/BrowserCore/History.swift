import Foundation

/// A page visited in a profile.
public struct HistoryEntry: Codable, Hashable, Sendable, Identifiable {
    public var url: URL
    public var title: String
    public var lastVisitedAt: Date
    public var visitCount: Int

    public var id: String { url.absoluteString }

    public init(url: URL, title: String, lastVisitedAt: Date, visitCount: Int = 1) {
        self.url = url
        self.title = title
        self.lastVisitedAt = lastVisitedAt
        self.visitCount = visitCount
    }
}

/// Where you've been, per profile, most recent first. Only web pages; never leaves the Mac.
public struct BrowsingHistory: Codable, Equatable, Sendable {
    public static let maxEntries = 5000
    /// Reloads and redirects within this time don't count as another visit.
    public static let revisitInterval: TimeInterval = 30

    public private(set) var entries: [HistoryEntry] = []

    public init(entries: [HistoryEntry] = []) {
        self.entries = entries
    }

    /// Records a visit, or updates the title of the latest one.
    public mutating func record(_ url: URL, title: String, at date: Date = Date()) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
        if let index = entries.firstIndex(where: { $0.url == url }) {
            var entry = entries.remove(at: index)
            if date.timeIntervalSince(entry.lastVisitedAt) >= Self.revisitInterval { entry.visitCount += 1 }
            entry.lastVisitedAt = max(entry.lastVisitedAt, date)
            if !title.isEmpty { entry.title = title }
            entries.insert(entry, at: 0)
        } else {
            entries.insert(HistoryEntry(url: url, title: title, lastVisitedAt: date), at: 0)
            if entries.count > Self.maxEntries { entries.removeLast(entries.count - Self.maxEntries) }
        }
    }

    /// Adds pages from elsewhere, like another browser's history: visits add up, the latest
    /// date wins, and the most recent pages are kept when there are too many.
    public mutating func merge(_ other: [HistoryEntry]) {
        guard !other.isEmpty else { return }
        var byURL: [URL: HistoryEntry] = [:]
        var order: [URL] = []
        for entry in entries + other {
            guard let scheme = entry.url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { continue }
            if var known = byURL[entry.url] {
                known.visitCount += entry.visitCount
                if entry.lastVisitedAt > known.lastVisitedAt {
                    known.lastVisitedAt = entry.lastVisitedAt
                    if !entry.title.isEmpty { known.title = entry.title }
                } else if known.title.isEmpty {
                    known.title = entry.title
                }
                byURL[entry.url] = known
            } else {
                byURL[entry.url] = entry
                order.append(entry.url)
            }
        }
        let merged = order.compactMap { byURL[$0] }
        // A stable sort: pages with the same date keep the order they came in.
        let sorted = merged.enumerated().sorted { a, b in
            a.element.lastVisitedAt != b.element.lastVisitedAt ? a.element.lastVisitedAt > b.element.lastVisitedAt : a.offset < b.offset
        }.map(\.element)
        entries = Array(sorted.prefix(Self.maxEntries))
    }

    public mutating func remove(_ url: URL) { entries.removeAll { $0.url == url } }
    public mutating func clear() { entries.removeAll() }

    /// Forgets every page last visited at or after `start`, and returns them.
    @discardableResult
    public mutating func removeVisits(since start: Date) -> [HistoryEntry] {
        let removed = entries.filter { $0.lastVisitedAt >= start }
        guard !removed.isEmpty else { return [] }
        entries.removeAll { $0.lastVisitedAt >= start }
        return removed
    }

    /// Best matches first: the text starting the site or the title, then visits, then recency.
    /// Empty text gives the most recent pages.
    public func search(_ query: String, limit: Int = 20, excluding: Set<URL> = []) -> [HistoryEntry] {
        let candidates = entries.lazy.filter { !excluding.contains($0.url) }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Array(candidates.prefix(limit)) }
        return candidates
            .compactMap { entry in CommandBarSearch.score(title: entry.title, url: entry.url, query: text).map { (entry, $0) } }
            .sorted { a, b in Self.ranks(a.0, a.1, before: b.0, b.1) }
            .prefix(limit)
            .map(\.0)
    }

    /// The order of `search`: a better match first, then more visits, then the latest visit.
    static func ranks(_ a: HistoryEntry, _ aScore: Int, before b: HistoryEntry, _ bScore: Int) -> Bool {
        if aScore != bScore { return aScore > bScore }
        if a.visitCount != b.visitCount { return a.visitCount > b.visitCount }
        return a.lastVisitedAt > b.lastVisitedAt
    }
}
