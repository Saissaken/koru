import Foundation

/// The Library's history (`library.show`): days, each split into parts of the day, each into
/// sites, latest first. Like Arc's and Safari's history, so a morning's reading on one site is
/// one row to open, not twenty. See docs/features/library.md.
public enum PartOfDay: String, Sendable, CaseIterable {
    case night, morning, afternoon, evening

    /// Night is midnight to 6, morning 6 to 12, afternoon 12 to 18, evening 18 to midnight.
    public init(hour: Int) {
        switch hour {
        case 6..<12: self = .morning
        case 12..<18: self = .afternoon
        case 18...: self = .evening
        default: self = .night
        }
    }
}

public struct HistorySite: Sendable, Equatable, Identifiable {
    /// The host without "www.", like "news.example".
    public var site: String
    /// Its pages, latest first.
    public var entries: [HistoryEntry]
    public var id: String { site }
}

public struct HistoryPart: Sendable, Equatable, Identifiable {
    public var part: PartOfDay
    public var sites: [HistorySite]
    public var id: String { part.rawValue }
}

public struct HistoryDay: Sendable, Equatable, Identifiable {
    /// The day's first moment, in the calendar's time zone.
    public var day: Date
    public var parts: [HistoryPart]
    public var id: Date { day }
}

extension BrowsingHistory {
    /// The pages matching `query` (all for an empty one), grouped by day, part of day and site,
    /// latest first. At most `limit` pages, the most recent.
    public func grouped(matching query: String = "", limit: Int = BrowsingHistory.maxEntries, calendar: Calendar = .current) -> [HistoryDay] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = text.isEmpty ? entries : entries.filter { entry in
            entry.title.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || entry.url.absoluteString.range(of: text, options: .caseInsensitive) != nil
        }
        let pages = matches.sorted { $0.lastVisitedAt > $1.lastVisitedAt }.prefix(limit)
        var days: [HistoryDay] = []
        for entry in pages {
            let day = calendar.startOfDay(for: entry.lastVisitedAt)
            let part = PartOfDay(hour: calendar.component(.hour, from: entry.lastVisitedAt))
            let site = entry.url.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? entry.url.absoluteString
            if days.last?.day != day { days.append(HistoryDay(day: day, parts: [])) }
            if days[days.count - 1].parts.last?.part != part {
                days[days.count - 1].parts.append(HistoryPart(part: part, sites: []))
            }
            let p = days[days.count - 1].parts.count - 1
            if let s = days[days.count - 1].parts[p].sites.firstIndex(where: { $0.site == site }) {
                days[days.count - 1].parts[p].sites[s].entries.append(entry)
            } else {
                days[days.count - 1].parts[p].sites.append(HistorySite(site: site, entries: [entry]))
            }
        }
        return days
    }
}

/// The Library's sections, for `library.show`'s `section` argument.
public enum LibrarySection: String, Sendable, CaseIterable {
    case history, downloads, archive, closed

    /// Reads `history`, `downloads`, `archive` or `closed`, ignoring case.
    public init?(argument: String) {
        self.init(rawValue: argument.trimmingCharacters(in: .whitespaces).lowercased())
    }
}
