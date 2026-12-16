import Foundation

/// Adds pages found by meaning to what ⌘T found by words. Words come first and stay where they
/// are: pages by meaning arrive a moment later, under them, so the line you're on never moves.
public enum SemanticRanking {
    public static let maxRelated = 3
    /// Below this cosine similarity a page isn't related, whatever its rank.
    public static let minSimilarity: Float = 0.3
    /// Fewer pages than this give no useful spread, so only `minSimilarity` applies.
    public static let minPagesForSpread = 30
    /// Hits this close to the best one are kept; further ones are noise next to a clear winner.
    public static let maxGapToBest: Float = 0.12

    /// How meaning and words are weighed, and how sure a hit must be to show. The defaults come
    /// from the macOS benchmark's English and Spanish eval (`SemanticEval`), which tries others.
    public struct Tuning: Equatable, Sendable {
        /// How much a full match of the query's words adds to a page's `zScore`.
        /// Measured 2026-12-16 with Apple's contextual model: 8 and 3.2 show 14 of 25 pages and 0 of
        /// 10 unrelated queries; plain averaged vectors showed 6 of 25. A title vector as well
        /// (tried) added nothing at the same false-alarm rate.
        public var lexicalWeight: Float
        /// With enough pages: the score (`zScore` plus words) a page needs to show.
        public var minScore: Float
        /// With enough pages: hits this far below the best one's score are left out.
        public var maxScoreGap: Float
        /// With few pages: a share of the query's words that shows a page whatever its similarity.
        public var minLexical: Float

        public init(lexicalWeight: Float = 8, minScore: Float = 3.2, maxScoreGap: Float = 1.5, minLexical: Float = 0.6) {
            self.lexicalWeight = lexicalWeight
            self.minScore = minScore
            self.maxScoreGap = maxScoreGap
            self.minLexical = minLexical
        }

        public static let standard = Tuning()
    }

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
        _ hits: [SemanticHit], indexSize: Int, tabs: [Tab], excluding current: Tab.ID? = nil, tuning: Tuning = .standard
    ) -> [CommandSuggestion] {
        var seen = Set<URL>()
        var lines: [CommandSuggestion] = []
        for hit in shown(hits, indexSize: indexSize, tuning: tuning) {
            guard seen.insert(hit.url).inserted else { continue }
            let tab = tabs.first { $0.url == hit.url }
            if let tab, tab.id == current { continue }
            lines.append(.related(hit.url, title: tab?.displayTitle ?? hit.title, tab: tab?.id))
            if lines.count == maxRelated { break }
        }
        return lines
    }

    /// The hits sure enough to show, best first.
    static func shown(_ hits: [SemanticHit], indexSize: Int, tuning: Tuning) -> [SemanticHit] {
        if indexSize >= minPagesForSpread {
            let good = hits.filter { $0.score >= tuning.minScore }.sorted { $0.score > $1.score }
            guard let best = good.first?.score else { return [] }
            return good.filter { best - $0.score <= tuning.maxScoreGap }
        }
        // Few pages: similarity alone, or most of the query's words.
        let good = hits.filter { $0.similarity >= minSimilarity || $0.lexical >= tuning.minLexical }
            .sorted { $0.similarity + $0.lexical > $1.similarity + $1.lexical }
        guard let best = good.map(\.similarity).max() else { return [] }
        return good.filter { best - $0.similarity <= maxGapToBest || $0.lexical >= tuning.minLexical }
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
