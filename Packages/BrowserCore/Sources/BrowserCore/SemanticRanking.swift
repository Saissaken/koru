import Foundation

/// Adds pages found by meaning to what ⌘T found by words. Words come first and stay where they
/// are: pages by meaning arrive a moment later, under them, so the line you're on never moves.
public enum SemanticRanking {
    public static let maxRelated = 3
    /// Below this cosine similarity a page isn't related, whatever its rank.
    public static let minSimilarity: Float = 0.3
    /// With enough pages, a related one must also stand out from the rest by this many standard
    /// deviations. Models differ in how close unrelated texts score; standing out is what counts.
    public static let minZScore: Float = 2.2
    /// Fewer pages than this give no useful spread, so only `minSimilarity` applies.
    public static let minPagesForSpread = 30
    /// Hits this close to the best one are kept; further ones are noise next to a clear winner.
    public static let maxGapToBest: Float = 0.12

    /// Whether the text is worth a search by meaning: two words, or one of four letters or more.
    /// Addresses aren't.
    public static func wantsMeaning(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, case .search? = AddressInput.resolve(text) else { return false }
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.count >= 2 || text.count >= 4
    }

    /// The hits good enough to show, as command bar lines. An open page becomes its tab.
    /// - Parameter indexSize: how many pages were searched, to know whether `zScore` means anything.
    public static func related(
        _ hits: [SemanticHit], indexSize: Int, tabs: [Tab], excluding current: Tab.ID? = nil
    ) -> [CommandSuggestion] {
        let usesSpread = indexSize >= minPagesForSpread
        let good = hits.filter { $0.similarity >= minSimilarity && (!usesSpread || $0.zScore >= minZScore) }
        guard let best = good.map(\.similarity).max() else { return [] }
        var seen = Set<URL>()
        var lines: [CommandSuggestion] = []
        for hit in good.sorted(by: { $0.similarity > $1.similarity }) where best - hit.similarity <= maxGapToBest {
            guard seen.insert(hit.url).inserted else { continue }
            let tab = tabs.first { $0.url == hit.url }
            if let tab, tab.id == current { continue }
            lines.append(.related(hit.url, title: tab?.displayTitle ?? hit.title, tab: tab?.id))
            if lines.count == maxRelated { break }
        }
        return lines
    }

    /// The command bar's lines: those found by words, then related pages not already among them.
    public static func merge(_ keyword: [CommandSuggestion], related: [CommandSuggestion]) -> [CommandSuggestion] {
        let shownPages = Set(keyword.compactMap(\.pageURL))
        let shownTabs = Set(keyword.compactMap { suggestion -> Tab.ID? in
            if case .switchToTab(let id, _, _) = suggestion { return id }
            return nil
        })
        let extra = related.filter { suggestion in
            guard let url = suggestion.pageURL, !shownPages.contains(url) else { return false }
            if case .related(_, _, let tab?) = suggestion, shownTabs.contains(tab) { return false }
            return true
        }
        return keyword + extra.prefix(maxRelated)
    }
}
