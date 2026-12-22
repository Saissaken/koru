import Foundation
import Testing
@testable import BrowserCore

/// The index folds text once; these check it ranks exactly like folding on every keystroke did.
@Suite struct CommandBarIndexTests {
    static let start = Date(timeIntervalSince1970: 1_000)

    let tabs: [Tab] = (0..<40).map { i in
        let hosts = ["www.lanacion.com.ar", "github.com", "mail.google.com", "developer.apple.com", "www.youtube.com"]
        let titles = ["Economía - LA NACION", "apple/swift: Pull Request #\(i)", "Inbox (\(i)) - Gmail", "Résumé of WWDC", "  "]
        return Tab(url: URL(string: "https://\(hosts[i % 5])/path/\(i)?q=Ítem\(i)"), title: titles[(i / 5) % 5],
                   lastActiveAt: CommandBarIndexTests.start.addingTimeInterval(Double(i)))
    }

    var history: BrowsingHistory {
        var history = BrowsingHistory()
        for i in 0..<30 {
            let url = URL(string: i.isMultiple(of: 3) ? "https://github.com/path/\(i)" : "https://docs.swift.org/página/\(i)")! // english-check: ignore (non-ASCII path)
            history.record(url, title: i.isMultiple(of: 2) ? "Swift Concurrency \(i)" : "Pull requests · Koru", at: Self.start.addingTimeInterval(Double(i * 60)))
        }
        return history
    }

    var commands: [CommandEntry] {
        CommandCatalog().entries { descriptor in
            descriptor.id == .profilesSwitch ? [CommandChoice(.string("w"), title: "Trabajo Día"), CommandChoice(.string("p"), title: "Personal")] : []
        }
    }

    static let phrases = ["github pull request review", "ECONOMÍA", "reload", "resume", "swift.org/pagina", "trabajo dia", "  www.lanac", "ítem1", "z"]

    static var queries: [String] {
        phrases.flatMap { phrase in phrase.indices.map { String(phrase[...$0]) } }
    }

    // The reference only knows prefixes and substrings; where it finds nothing, a fuzzy match
    // (`FuzzyMatchTests`) may still score, always below every substring match.
    @Test func pageScoresMatchFoldingEachTime() {
        for query in Self.queries {
            for tab in tabs {
                let score = CommandBarSearch.score(tab, query: query)
                if let expected = reference(title: tab.displayTitle, url: tab.url, query: query) {
                    #expect(score == expected, "\(query)")
                } else {
                    #expect(score.map { (1...Fuzzy.pageCeiling).contains($0) } ?? true, "\(query)")
                }
            }
        }
    }

    @Test func commandScoresMatchFoldingEachTime() {
        for query in Self.queries {
            for entry in commands {
                let score = CommandBarSearch.score(entry, query: query)
                if let expected = reference(entry, query: query) {
                    #expect(score == expected, "\(query)")
                } else {
                    #expect(score.map { (1...Fuzzy.commandCeiling).contains($0) || $0 == Fuzzy.commandAcronymScore } ?? true, "\(query)")
                }
            }
        }
    }

    @Test func reusedIndexGivesTheSameSuggestions() {
        let current = tabs[7].id
        let index = CommandBarIndex(tabs: tabs, excluding: current, commands: commands, history: history)
        for query in Self.queries + ["", "   "] {
            let fresh = CommandBarSearch.suggestions(for: query, tabs: tabs, excluding: current, commands: commands, history: history)
            #expect(CommandBarSearch.suggestions(for: query, in: index) == fresh, "\(query)")
        }
    }

    @Test func historyKeepsTheOrderOfSearch() {
        let index = CommandBarIndex(tabs: tabs, history: history)
        let open = Set(tabs.compactMap(\.url))
        // Blank text lists recent tabs only, while `search` lists recent pages.
        for query in Self.queries where !query.trimmingCharacters(in: .whitespaces).isEmpty {
            let expected = history.search(query, limit: CommandBarSearch.maxHistoryResults, excluding: open).map { "history:\($0.url.absoluteString)" }
            let found = CommandBarSearch.suggestions(for: query, in: index).map(\.id).filter { $0.hasPrefix("history:") }
            #expect(found == expected, "\(query)")
        }
    }

    @Test func knowsWhenItIsOutOfDate() {
        let index = CommandBarIndex(tabs: tabs, excluding: tabs[0].id, commands: commands, history: history)
        #expect(index.isCurrent(tabs: tabs, excluding: tabs[0].id, history: history))
        #expect(!index.isCurrent(tabs: tabs, excluding: tabs[1].id, history: history))

        var renamed = tabs
        renamed[3].title = "Señal Nueva" // english-check: ignore (diacritics fold to "senal")
        #expect(!index.isCurrent(tabs: renamed, excluding: tabs[0].id, history: history))
        let updated = index.updating(tabs: renamed, excluding: tabs[0].id, history: history)
        #expect(updated.isCurrent(tabs: renamed, excluding: tabs[0].id, history: history))
        #expect(CommandBarSearch.suggestions(for: "senal", in: updated).contains { $0.id == "tab:\(renamed[3].id.uuidString)" })
        #expect(CommandBarSearch.suggestions(for: "reload", in: updated) == CommandBarSearch.suggestions(for: "reload", in: index))
    }

    // MARK: How matching worked before the index: everything folded for every query.

    private func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private func firstScore(_ rules: [(matches: Bool, score: Int)]) -> Int? {
        rules.first(where: \.matches)?.score
    }

    private func reference(title: String, url: URL?, query: String) -> Int? {
        let q = fold(query)
        guard !q.isEmpty else { return nil }
        let folded = fold(title)
        let host = HostName.withoutWWW(fold(url?.host ?? ""))
        let anyWord = folded.split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(q) }
        return firstScore([
            (host.hasPrefix(q), 120), (folded.hasPrefix(q), 110), (anyWord, 90),
            (host.contains(q), 70), (folded.contains(q), 60), (fold(url?.absoluteString ?? "").contains(q), 40),
        ])
    }

    private func reference(_ entry: CommandEntry, query: String) -> Int? {
        let q = fold(query)
        guard !q.isEmpty else { return nil }
        let folded = fold(entry.choiceTitle.map { "\(entry.descriptor.title) \($0)" } ?? entry.descriptor.title)
        let choice = fold(entry.choiceTitle ?? "")
        let long = q.count >= 2
        return firstScore([
            (folded.hasPrefix(q) || (!choice.isEmpty && choice.hasPrefix(q)), 105),
            (long && fold(entry.descriptor.title).split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(q) }, 85),
            (long && folded.split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(q) }, 80),
            (long && entry.keywords.map { fold($0) }.contains { $0.hasPrefix(q) }, 75),
            (q.count >= 3 && folded.contains(q), 50),
        ])
    }
}
