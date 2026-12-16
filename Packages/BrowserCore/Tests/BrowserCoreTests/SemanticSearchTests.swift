import Foundation
import Testing
@testable import BrowserCore

/// A stand-in for the Mac's models: words hashed into buckets, with a few synonyms sharing one,
/// so "film" finds a page about movies. Deterministic, so ranking is tested exactly.
struct FakeEmbedder: SemanticEmbedder {
    var modelID = "fake-1"
    var dimension = 64
    static let synonyms = ["film": "movie", "cinema": "movie", "pelicula": "movie", "recipe": "cook", "cooking": "cook", "receta": "cook"]

    func embed(_ text: String) -> [Float]? {
        var vector = [Float](repeating: 0, count: dimension)
        let words = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 2 }
        guard !words.isEmpty else { return nil }
        for word in words {
            let root = Self.synonyms[word] ?? word
            vector[Int(SemanticText.hash(root) % UInt64(dimension))] += 1
        }
        return vector
    }
}

@Suite struct SemanticIndexTests {
    let embedder = FakeEmbedder()

    func url(_ path: String) -> URL { URL(string: "https://example.com/\(path)")! }

    func index(_ pages: [(String, String)]) -> SemanticIndex {
        var index = SemanticIndex(modelID: embedder.modelID, dimension: embedder.dimension)
        for (path, text) in pages {
            index.upsert(url(path), title: path, vector: embedder.embed(text)!, contentHash: SemanticText.hash(text))
        }
        return index
    }

    @Test func quantizationKeepsDirection() throws {
        let vector: [Float] = [3, -4, 0.5, 0, 12, -7]
        let (q, scale) = try #require(SemanticIndex.quantize(vector))
        let norm = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
        for (a, b) in zip(vector, q) { #expect(abs(a / norm - Float(b) * scale) < 0.01) }
        #expect(SemanticIndex.quantize([0, 0, 0]) == nil)
    }

    @Test func findsTheClosestPageFirst() {
        let index = index([("movies", "best movie of the year review"), ("pasta", "cook pasta at home"), ("taxes", "file your taxes online")])
        let hits = index.search(embedder.embed("a good film review")!, limit: 2)
        #expect(hits.first?.url == url("movies"))
        #expect(hits.count == 2)
        #expect(hits[0].similarity > hits[1].similarity)
        #expect(hits[0].similarity <= 1.0001)
    }

    @Test func selfSimilarityIsOne() {
        let index = index([("a", "swift concurrency actors")])
        let hit = index.search(embedder.embed("swift concurrency actors")!).first
        #expect(abs((hit?.similarity ?? 0) - 1) < 0.02)
    }

    @Test func upsertReplacesAndSkipsUnchangedText() {
        var index = index([("a", "one two three")])
        #expect(!index.needsEmbedding(url("a"), contentHash: SemanticText.hash("one two three")))
        #expect(index.needsEmbedding(url("a"), contentHash: SemanticText.hash("changed text")))
        index.upsert(url("a"), title: "New", vector: embedder.embed("movie night")!, contentHash: 7)
        #expect(index.count == 1)
        #expect(index.entry(for: url("a"))?.title == "New")
        #expect(index.search(embedder.embed("film")!).first?.url == url("a"))
    }

    @Test func wrongSizeVectorsAreIgnored() {
        var index = SemanticIndex(modelID: "m", dimension: 4)
        index.upsert(url("a"), title: "", vector: [1, 2, 3], contentHash: 1)
        #expect(index.isEmpty)
        #expect(index.search([1, 2, 3]).isEmpty)
    }

    @Test func anotherModelStartsOver() {
        var index = index([("a", "one two three")])
        index.adopt(modelID: embedder.modelID, dimension: embedder.dimension)
        #expect(index.count == 1)
        index.adopt(modelID: "fake-2", dimension: 64)
        #expect(index.isEmpty)
        #expect(index.modelID == "fake-2")
    }

    @Test func retainDropsForgottenPagesAndKeepsVectors() {
        var index = index([("a", "movie night"), ("b", "cook pasta"), ("c", "file taxes")])
        let before = index.vector(for: url("c"))
        index.retain { $0 != url("b") }
        #expect(index.count == 2)
        #expect(!index.contains(url("b")))
        #expect(index.vector(for: url("c")) == before)
        #expect(index.search(embedder.embed("taxes")!).first?.url == url("c"))
        index.remove(url("a"))
        #expect(index.count == 1)
    }

    @Test func fileRoundTrips() throws {
        let original = index([("a", "movie night"), ("b", "cook pasta ñandú")])  // english-check: ignore
        let decoded = try #require(SemanticIndex(decoding: original.encoded()))
        #expect(decoded == original)
    }

    @Test func truncatedOrForeignDataIsRejected() {
        let data = index([("a", "movie night")]).encoded()
        #expect(SemanticIndex(decoding: data.dropLast(3)) == nil)
        #expect(SemanticIndex(decoding: Data("{\"json\":true}".utf8)) == nil)
        #expect(SemanticIndex(decoding: Data()) == nil)
    }

    @Test func storeSetsAsideAnUnreadableFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("semantic-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SemanticIndexStore(url: folder.appendingPathComponent("SemanticIndex.bin"))
        #expect(store.load() == nil)
        let original = index([("a", "movie night")])
        try store.save(original)
        #expect(store.load() == original)
        try Data("garbage".utf8).write(to: store.url)
        #expect(store.load() == nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.contains { $0.contains("unreadable") })
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
    }

    @Test func zScoreMarksTheOneThatStandsOut() {
        var pages = (0..<40).map { ("filler\($0)", "lorem ipsum dolor sit amet \($0) consectetur") }
        pages.append(("movies", "movie review cinema"))
        let index = index(pages)
        let hits = index.search(embedder.embed("film review")!, limit: 3)
        #expect(hits.first?.url == url("movies"))
        #expect((hits.first?.zScore ?? 0) > SemanticRanking.minZScore)
    }
}

@Suite struct SemanticTextTests {
    @Test func composeCollapsesAndCaps() {
        let text = SemanticText.compose(title: "  Title\n", description: "A  short\tdescription", body: String(repeating: "word ", count: 1000))
        #expect(text.hasPrefix("Title. A short description. word word"))
        #expect(text.count <= SemanticText.maxCharacters)
        #expect(!text.hasSuffix(" "))
        #expect(SemanticText.compose(title: "Same", description: "Same") == "Same")
    }

    @Test func hashIsStable() {
        #expect(SemanticText.hash("hello") == 0xa430_d846_80aa_bd0b)
        #expect(SemanticText.hash("hello") != SemanticText.hash("hellO"))
    }

    @Test func onlyWebPagesAreIndexed() {
        #expect(SemanticText.isIndexable(URL(string: "https://a.com")!))
        #expect(SemanticText.isIndexable(URL(string: "http://127.0.0.1:8080/x")!))
        #expect(!SemanticText.isIndexable(URL(string: "file:///Users/me/notes.txt")!))
        #expect(!SemanticText.isIndexable(URL(string: "about:blank")!))
    }

    @Test func captureSkipsPasswordPages() {
        #expect(SemanticText.captureScript.contains("input[type=\"password\"]"))
        #expect(SemanticText.captureScript.contains("return null"))
    }

    @Test func policyWorksOnPowerOrIdle() {
        #expect(IndexingPolicy.mayIndex(.init(isOnACPower: true, idleSeconds: 0)))
        #expect(!IndexingPolicy.mayIndex(.init(isOnACPower: false, idleSeconds: 5)))
        #expect(IndexingPolicy.mayIndex(.init(isOnACPower: false, idleSeconds: 61)))
        #expect(!IndexingPolicy.mayIndex(.init(isOnACPower: false, idleSeconds: 600, isLowPowerMode: true)))
        #expect(!IndexingPolicy.mayIndex(.init(isOnACPower: true, idleSeconds: 600, thermal: .serious)))
        #expect(IndexingPolicy.mayIndex(.init(isOnACPower: true, idleSeconds: 0, thermal: .fair)))
        #expect(IndexingPolicy.reasonToWait(.init(isOnACPower: true, idleSeconds: 0)) == nil)
        #expect(IndexingPolicy.reasonToWait(.init(isOnACPower: false, idleSeconds: 0)) != nil)
    }

    @Test func queueDedupesAndCaps() {
        var queue = SemanticQueue()
        let a = URL(string: "https://a.com")!
        queue.add(PendingPage(url: a, title: "A", text: "old"))
        queue.add(PendingPage(url: URL(string: "https://b.com")!, title: "B", text: ""))
        queue.add(PendingPage(url: a, title: "A", text: "new"))
        queue.add(PendingPage(url: URL(string: "about:blank")!, title: "", text: ""))
        #expect(queue.count == 2)
        #expect(queue.next()?.title == "B")
        #expect(queue.next()?.text == "new")
        #expect(queue.next() == nil)
        for i in 0..<(SemanticQueue.capacity + 10) { queue.add(PendingPage(url: URL(string: "https://x.com/\(i)")!, title: "", text: "")) }
        #expect(queue.count == SemanticQueue.capacity)
        #expect(queue.pages.first?.url.absoluteString == "https://x.com/10")
    }

    @Test func backfillTakesUnindexedHistory() {
        var history = BrowsingHistory()
        let start = Date(timeIntervalSince1970: 1000)
        for i in 0..<5 { history.record(URL(string: "https://h.com/\(i)")!, title: i == 2 ? "" : "Page \(i)", at: start.addingTimeInterval(Double(i) * 60)) }
        var index = SemanticIndex(modelID: "m", dimension: 2)
        index.upsert(URL(string: "https://h.com/4")!, title: "Page 4", vector: [1, 0], contentHash: 1)
        let pages = SemanticQueue.backfill(from: history, index: index, skipping: [URL(string: "https://h.com/3")!], limit: 10)
        #expect(pages.map(\.url.absoluteString) == ["https://h.com/1", "https://h.com/0"])
        #expect(SemanticQueue.backfill(from: history, index: index, skipping: [], limit: 1).count == 1)
    }
}

@Suite struct SemanticRankingTests {
    let movies = URL(string: "https://films.example/review")!
    let pasta = URL(string: "https://food.example/pasta")!

    func hit(_ url: URL, _ similarity: Float, z: Float = 5) -> SemanticHit {
        SemanticHit(url: url, title: url.lastPathComponent, similarity: similarity, zScore: z)
    }

    @Test func wantsMeaningForWordsNotAddresses() {
        #expect(SemanticRanking.wantsMeaning("that pasta recipe"))
        #expect(SemanticRanking.wantsMeaning("pasta"))
        #expect(!SemanticRanking.wantsMeaning("pa"))
        #expect(!SemanticRanking.wantsMeaning("   "))
        #expect(!SemanticRanking.wantsMeaning("github.com"))
    }

    @Test func thresholdsAndSpread() {
        // Small index: similarity alone.
        #expect(SemanticRanking.related([hit(movies, 0.6, z: 0)], indexSize: 5, tabs: []).count == 1)
        #expect(SemanticRanking.related([hit(movies, 0.2)], indexSize: 5, tabs: []).isEmpty)
        // Large index: it must also stand out.
        #expect(SemanticRanking.related([hit(movies, 0.6, z: 1)], indexSize: 500, tabs: []).isEmpty)
        #expect(SemanticRanking.related([hit(movies, 0.6, z: 3)], indexSize: 500, tabs: []).count == 1)
    }

    @Test func farBehindTheBestIsDropped() {
        let lines = SemanticRanking.related([hit(movies, 0.8), hit(pasta, 0.5)], indexSize: 5, tabs: [])
        #expect(lines.map(\.pageURL) == [movies])
    }

    @Test func capsAndDedupes() {
        let urls = (0..<6).map { URL(string: "https://e.com/\($0)")! }
        let hits = urls.map { hit($0, 0.7) } + [hit(urls[0], 0.7)]
        let lines = SemanticRanking.related(hits, indexSize: 5, tabs: [])
        #expect(lines.count == SemanticRanking.maxRelated)
        #expect(Set(lines.compactMap(\.pageURL)).count == lines.count)
    }

    @Test func openPageBecomesItsTabAndCurrentTabIsSkipped() {
        let tab = Tab(url: movies, title: "Movie Review — Films")
        let lines = SemanticRanking.related([hit(movies, 0.7)], indexSize: 5, tabs: [tab])
        #expect(lines == [.related(movies, title: "Movie Review — Films", tab: tab.id)])
        #expect(SemanticRanking.related([hit(movies, 0.7)], indexSize: 5, tabs: [tab], excluding: tab.id).isEmpty)
    }

    @Test func mergeKeepsKeywordLinesFirstAndSkipsDuplicates() {
        let tab = Tab(url: movies, title: "Movies")
        let keyword: [CommandSuggestion] = [.search("good film"), .switchToTab(tab.id, title: "Movies", url: movies)]
        let related: [CommandSuggestion] = [.related(movies, title: "Movies", tab: tab.id), .related(pasta, title: "Pasta", tab: nil)]
        let merged = SemanticRanking.merge(keyword, related: related)
        #expect(merged == keyword + [.related(pasta, title: "Pasta", tab: nil)])
        #expect(SemanticRanking.merge([.history(pasta, title: "Pasta")], related: related).count == 2)
    }

    @Test func endToEndWithFakeEmbedder() {
        let embedder = FakeEmbedder()
        var index = SemanticIndex(modelID: embedder.modelID, dimension: embedder.dimension)
        let pages: [(URL, String)] = [
            (movies, "The best movie of the year, reviewed"),
            (pasta, "Cook fresh pasta at home in ten minutes"),
            (URL(string: "https://tax.example")!, "File your taxes online before April"),
        ]
        for (url, text) in pages {
            index.upsert(url, title: text, vector: embedder.embed(text)!, contentHash: SemanticText.hash(text))
        }
        let query = "receta de pasta"
        #expect(SemanticRanking.wantsMeaning(query))
        let hits = index.search(embedder.embed(query)!, limit: 5)
        let lines = SemanticRanking.related(hits, indexSize: index.count, tabs: [])
        #expect(lines.first?.pageURL == pasta)
        let keyword = CommandBarSearch.suggestions(for: query, tabs: [])
        let merged = SemanticRanking.merge(keyword, related: lines)
        #expect(merged.first == .search(query))
        #expect(merged.contains { $0.id == "related:\(pasta.absoluteString)" })
    }

    @Test func countUnitHasANoiseFloor() {
        #expect(PerformanceUnit.count.noiseFloor == 1)
    }
}
