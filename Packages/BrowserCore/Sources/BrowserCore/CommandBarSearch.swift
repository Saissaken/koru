import Foundation

/// What the command bar offers for a piece of typed text.
public enum CommandSuggestion: Equatable, Sendable, Identifiable {
    case open(URL)
    case search(String)
    case switchToTab(Tab.ID, title: String, url: URL?)

    public var id: String {
        switch self {
        case .open(let url): "open:\(url.absoluteString)"
        case .search(let query): "search:\(query)"
        case .switchToTab(let id, _, _): "tab:\(id.uuidString)"
        }
    }
}

/// Ranks suggestions for the command bar. Pure, so it's tested on Linux.
public enum CommandBarSearch {
    public static let maxTabResults = 6

    /// - Parameter excluding: the tab the bar was opened from, which you don't need to switch to.
    public static func suggestions(for raw: String, tabs: [Tab], excluding current: Tab.ID? = nil) -> [CommandSuggestion] {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = tabs.filter { $0.id != current }

        guard !text.isEmpty else {
            // Empty: recent tabs, most recently used first.
            return candidates
                .sorted { $0.lastActiveAt > $1.lastActiveAt }
                .prefix(maxTabResults)
                .map(switchTo)
        }

        var results: [CommandSuggestion] = []
        switch AddressInput.resolve(text) {
        case .url(let url): results.append(.open(url))
        case .search(let query): results.append(.search(query))
        case nil: break
        }

        let scored = candidates
            .compactMap { tab in score(tab, query: text).map { (tab: tab, score: $0) } }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.tab.lastActiveAt > $1.tab.lastActiveAt }
            .prefix(maxTabResults)
        let tabMatches = scored.map { switchTo($0.tab) }

        // A strong tab match (host or title starts with the text) beats the generic action, like Arc.
        if let best = scored.first, best.score >= 100 {
            return [tabMatches[0]] + results + tabMatches.dropFirst()
        }
        return results + tabMatches
    }

    /// Higher is better; nil means no match.
    static func score(_ tab: Tab, query: String) -> Int? {
        let q = normalize(query)
        guard !q.isEmpty else { return nil }
        let title = normalize(tab.displayTitle)
        let host = normalize(tab.url?.host ?? "").replacingOccurrences(of: "www.", with: "")
        let address = normalize(tab.url?.absoluteString ?? "")

        if host.hasPrefix(q) { return 120 }
        if title.hasPrefix(q) { return 110 }
        if title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { return 90 }
        if host.contains(q) { return 70 }
        if title.contains(q) { return 60 }
        if address.contains(q) { return 40 }
        return nil
    }

    private static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func switchTo(_ tab: Tab) -> CommandSuggestion {
        .switchToTab(tab.id, title: tab.displayTitle, url: tab.url)
    }
}
