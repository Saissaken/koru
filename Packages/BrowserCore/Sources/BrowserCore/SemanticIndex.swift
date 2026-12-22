import Foundation

// Search by meaning: each page visited in a profile keeps a "fingerprint" of what it's about
// (an embedding vector from a model on the Mac), so ⌘T can find it by meaning as well as by
// its words. Everything here stays on the Mac.

/// Turns text into a vector of its meaning. The Mac's models live in BrowserUI; tests use a fake.
public protocol SemanticEmbedder: Sendable {
    /// Changes when the model changes: an index made with another model is thrown away.
    var modelID: String { get }
    var dimension: Int { get }
    /// Nil when the model can't read the text (empty, or a script it doesn't know).
    func embed(_ text: String) -> [Float]?
}

/// A page that matched by meaning.
public struct SemanticHit: Equatable, Sendable {
    public var url: URL
    public var title: String
    /// Cosine similarity, from -1 to 1.
    public var similarity: Float
    /// How far above the other pages this one is, in standard deviations. Models differ in how
    /// close unrelated texts score, so the command bar trusts this more than `similarity`.
    public var zScore: Float
    /// How much of the query's words (weighted by how rare they are) the page has, from 0 to 1.
    public var lexical: Float
    /// What hits are ranked by: `zScore` plus the weighted `lexical` part.
    public var score: Float

    public init(url: URL, title: String, similarity: Float, zScore: Float, lexical: Float = 0, score: Float? = nil) {
        self.url = url
        self.title = title
        self.similarity = similarity
        self.zScore = zScore
        self.lexical = lexical
        self.score = score ?? zScore
    }
}

/// One profile's fingerprints. Vectors are kept unit length and quantized to 8 bits with a scale
/// each, so 5,000 pages fit in a few megabytes and a search is one pass of integer dot products.
public struct SemanticIndex: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var url: URL
        public var title: String
        /// `SemanticText.hash` of the text that was embedded: unchanged pages aren't embedded again.
        public var contentHash: UInt64
        public var indexedAt: Date
        public var scale: Float
        /// Word stems of the title and of the rest of the text (`SemanticTerms`), for the words part of a search.
        public var titleTerms: Set<String> = []
        public var terms: Set<String> = []
    }

    public private(set) var modelID: String
    public private(set) var dimension: Int
    public private(set) var entries: [Entry] = []
    /// Every entry's quantized vector, one after another.
    private var vectors: [Int8] = []
    private var positions: [URL: Int] = [:]

    public init(modelID: String = "", dimension: Int = 0) {
        self.modelID = modelID
        self.dimension = dimension
    }

    public var count: Int { entries.count }
    public var isEmpty: Bool { entries.isEmpty }

    public func entry(for url: URL) -> Entry? { positions[url].map { entries[$0] } }

    public func contains(_ url: URL) -> Bool { positions[url] != nil }

    /// Whether the page needs embedding: new, or its text changed.
    public func needsEmbedding(_ url: URL, contentHash: UInt64) -> Bool {
        entry(for: url)?.contentHash != contentHash
    }

    /// Switches to another model. The old vectors mean nothing to it, so they go.
    public mutating func adopt(modelID: String, dimension: Int) {
        guard modelID != self.modelID || dimension != self.dimension else { return }
        self = SemanticIndex(modelID: modelID, dimension: dimension)
    }

    /// Adds or replaces a page. Vectors of the wrong size are ignored.
    /// - Parameter text: what was embedded; its words are kept as stems for the words part of a search.
    public mutating func upsert(_ url: URL, title: String, vector: [Float], contentHash: UInt64, text: String = "", at date: Date = Date()) {
        guard vector.count == dimension, dimension > 0, let packed = Self.quantize(vector) else { return }
        let (quantized, scale) = packed
        let titleTerms = SemanticTerms.stems(title)
        let entry = Entry(url: url, title: title, contentHash: contentHash, indexedAt: date, scale: scale,
                          titleTerms: titleTerms, terms: SemanticTerms.stems(text).subtracting(titleTerms))
        if let position = positions[url] {
            entries[position] = entry
            vectors.replaceSubrange(position * dimension..<(position + 1) * dimension, with: quantized)
        } else {
            positions[url] = entries.count
            entries.append(entry)
            vectors.append(contentsOf: quantized)
        }
    }

    /// Keeps the title in step with history without embedding again.
    public mutating func updateTitle(_ url: URL, to title: String) {
        guard let position = positions[url], !title.isEmpty else { return }
        entries[position].title = title
        entries[position].titleTerms = SemanticTerms.stems(title)
    }

    public mutating func remove(_ url: URL) {
        retain { $0 != url }
    }

    /// Drops pages that history forgot.
    public mutating func retain(_ keep: (URL) -> Bool) {
        let kept = entries.indices.filter { keep(entries[$0].url) }
        guard kept.count != entries.count else { return }
        var newVectors: [Int8] = []
        newVectors.reserveCapacity(kept.count * dimension)
        for i in kept { newVectors.append(contentsOf: vectors[i * dimension..<(i + 1) * dimension]) }
        entries = kept.map { entries[$0] }
        vectors = newVectors
        positions = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($1.url, $0) })
    }

    public mutating func clear() {
        self = SemanticIndex(modelID: modelID, dimension: dimension)
    }

    /// The closest pages to a query, best first.
    ///
    /// Meaning: cosine similarity to the query vector. With enough pages (`SemanticRanking.minPagesForSpread`)
    /// the vectors are first centered on their mean: averaged token vectors all point roughly the same
    /// way, and taking that shared part out is what makes related pages stand out from the rest.
    /// Words: the query's word stems that a page has, weighted by how rare they are, added with
    /// `lexicalWeight` so an exact word helps without drowning the meaning.
    public func search(
        _ query: [Float], text: String = "", limit: Int = 10, minSimilarity: Float = -1,
        centered: Bool = true, lexicalWeight: Float = SemanticRanking.Tuning.standard.lexicalWeight
    ) -> [SemanticHit] {
        guard query.count == dimension, !entries.isEmpty, limit > 0 else { return [] }
        let isLarge = entries.count >= SemanticRanking.minPagesForSpread
        guard let similarities = similarities(to: query, centered: centered && isLarge) else { return [] }
        let lexical = lexicalWeight > 0 ? lexicalScores(text) : nil
        let (mean, deviation) = Self.meanAndDeviation(similarities)
        var hits: [SemanticHit] = []
        hits.reserveCapacity(entries.count)
        for (i, entry) in entries.enumerated() where similarities[i] >= minSimilarity || (lexical?[i] ?? 0) > 0 {
            let z = deviation > 0.0001 ? (similarities[i] - mean) / deviation : 0
            let words = lexical?[i] ?? 0
            // A small index has no useful spread: rank by similarity, words added gently.
            let score = isLarge ? z + lexicalWeight * words : similarities[i] + 0.25 * lexicalWeight * words
            hits.append(SemanticHit(url: entry.url, title: entry.title, similarity: similarities[i], zScore: z, lexical: words, score: score))
        }
        hits.sort { $0.score > $1.score }
        return Array(hits.prefix(limit))
    }

    /// Cosine similarity of every page to the query, centered on the pages' mean vector or not.
    private func similarities(to query: [Float], centered: Bool) -> [Float]? {
        let norm = query.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard norm > 0, norm.isFinite else { return nil }
        let center = centered ? meanVector() : nil
        var q = query.map { $0 / norm }
        if let center { for j in 0..<dimension { q[j] -= center[j] } }
        let qNorm = q.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard qNorm > 0.000_1 else { return centered ? similarities(to: query, centered: false) : nil }
        let qDotCenter = center.map { c in zip(q, c).reduce(0) { $0 + $1.0 * $1.1 } } ?? 0
        let centerNorm2 = center.map { c in c.reduce(0) { $0 + $1 * $1 } } ?? 0
        var scores = [Float](repeating: 0, count: entries.count)
        let zero = [Float](repeating: 0, count: dimension)
        q.withUnsafeBufferPointer { qp in
            (center ?? zero).withUnsafeBufferPointer { cp in
                vectors.withUnsafeBufferPointer { vp in
                    for i in 0..<entries.count {
                        var qv: Float = 0, cv: Float = 0, vv: Float = 0
                        let base = i * dimension
                        for j in 0..<dimension {
                            let v = Float(vp[base + j])
                            qv += qp[j] * v
                            cv += cp[j] * v
                            vv += v * v
                        }
                        let s = entries[i].scale
                        // |v - c|² = |v|² - 2 v·c + |c|²; q is already centered.
                        let length = (vv * s * s - 2 * cv * s + centerNorm2).squareRoot()
                        scores[i] = length > 0.000_1 ? (qv * s - qDotCenter) / (qNorm * length) : 0
                    }
                }
            }
        }
        return scores
    }

    /// The average of every page's vector.
    private func meanVector() -> [Float] {
        var sum = [Float](repeating: 0, count: dimension)
        for (i, entry) in entries.enumerated() {
            let base = i * dimension
            for j in 0..<dimension { sum[j] += Float(vectors[base + j]) * entry.scale }
        }
        let count = Float(entries.count)
        return sum.map { $0 / count }
    }

    /// For each page, the share of the query's stems it has, weighted by how rare each stem is
    /// across pages (IDF). Stems in the title count fully, elsewhere 0.7. Nil without query words.
    func lexicalScores(_ text: String) -> [Float]? {
        let stems = SemanticTerms.stems(text)
        guard !stems.isEmpty else { return nil }
        let n = Float(entries.count)
        var weights: [String: Float] = [:]
        for stem in stems {
            let df = Float(entries.reduce(0) { $0 + ($1.titleTerms.contains(stem) || $1.terms.contains(stem) ? 1 : 0) })
            weights[stem] = log(1 + (n - df + 0.5) / (df + 0.5))
        }
        let total = weights.values.reduce(0, +)
        guard total > 0 else { return nil }
        return entries.map { entry in
            var matched: Float = 0
            for (stem, weight) in weights {
                if entry.titleTerms.contains(stem) { matched += weight } else if entry.terms.contains(stem) { matched += 0.7 * weight }
            }
            return matched / total
        }
    }

    // MARK: Vectors

    /// Unit length, then 8 bits per number with one scale. Nil for an empty or all-zero vector.
    static func quantize(_ vector: [Float]) -> ([Int8], Float)? {
        let norm = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard norm > 0, norm.isFinite else { return nil }
        let peak = vector.reduce(0) { max($0, abs($1)) } / norm
        guard peak > 0 else { return nil }
        let scale = peak / 127
        let quantized = vector.map { Int8(clamping: Int(($0 / norm / scale).rounded())) }
        return (quantized, scale)
    }

    /// The stored vector of a page, back as unit-length floats. For tests and diagnostics.
    public func vector(for url: URL) -> [Float]? {
        guard let position = positions[url] else { return nil }
        let scale = entries[position].scale
        return vectors[position * dimension..<(position + 1) * dimension].map { Float($0) * scale }
    }

    private static func meanAndDeviation(_ values: [Float]) -> (Float, Float) {
        guard values.count > 1 else { return (values.first ?? 0, 0) }
        let mean = values.reduce(0, +) / Float(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(values.count)
        return (mean, variance.squareRoot())
    }
}

// MARK: - File

extension SemanticIndex {
    /// `KSI` and a format number, then the model, then each page.
    static let magic: [UInt8] = Array("KSI".utf8)
    static let formatVersion: UInt8 = 2

    public func encoded() -> Data {
        var w = BinaryWriter()
        w.bytes(Self.magic)
        w.bytes([Self.formatVersion])
        w.string(modelID)
        w.uint32(UInt32(dimension))
        w.uint32(UInt32(entries.count))
        for (i, entry) in entries.enumerated() {
            w.string(entry.url.absoluteString)
            w.string(entry.title)
            w.uint64(entry.contentHash)
            w.uint64(entry.indexedAt.timeIntervalSinceReferenceDate.bitPattern)
            w.uint32(entry.scale.bitPattern)
            w.string(entry.titleTerms.sorted().joined(separator: " "))
            w.string(entry.terms.sorted().joined(separator: " "))
            w.bytes(vectors[i * dimension..<(i + 1) * dimension].map { UInt8(bitPattern: $0) })
        }
        return w.data
    }

    /// Nil when the data isn't an index this version can read.
    public init?(decoding data: Data) {
        var r = BinaryReader(data)
        guard r.bytes(Self.magic.count) == Self.magic, r.bytes(1) == [Self.formatVersion],
              let modelID = r.string(), let dimension = r.uint32().map(Int.init), let count = r.uint32().map(Int.init),
              dimension <= 8192
        else { return nil }
        self.init(modelID: modelID, dimension: dimension)
        entries.reserveCapacity(min(count, 100_000))
        for _ in 0..<count {
            guard let address = r.string(), let url = URL(string: address), let title = r.string(),
                  let hash = r.uint64(), let date = r.uint64(), let scale = r.uint32(),
                  let titleTerms = r.string(), let terms = r.string(), let vector = r.bytes(dimension)
            else { return nil }
            guard positions[url] == nil else { continue }
            positions[url] = entries.count
            entries.append(Entry(url: url, title: title, contentHash: hash,
                                 indexedAt: Date(timeIntervalSinceReferenceDate: Double(bitPattern: date)), scale: Float(bitPattern: scale),
                                 titleTerms: Self.terms(titleTerms), terms: Self.terms(terms)))
            vectors.append(contentsOf: vector.map { Int8(bitPattern: $0) })
        }
        guard r.isAtEnd else { return nil }
    }
}

extension SemanticIndex {
    static func terms(_ joined: String) -> Set<String> {
        Set(joined.split(separator: " ").map(String.init))
    }
}

/// Reads and writes a profile's `SemanticIndex.bin`. Writes are atomic; a file that can't be read
/// is moved aside, never overwritten, like `JSONFileStore`.
public struct SemanticIndexStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public func load() -> SemanticIndex? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let data = try? Data(contentsOf: url), let index = SemanticIndex(decoding: data) { return index }
        SaveProblems.shared.report(.setAside, url)
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).bin")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
    }

    /// Encodes `index` on the caller's thread and queues it on `writer` (flushed on quit).
    public func save(_ index: SemanticIndex, with writer: BackgroundFileWriter) {
        writer.write(index.encoded(), to: url)
    }

    public func save(_ index: SemanticIndex) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try index.encoded().write(to: url, options: .atomic)
    }
}

// MARK: - Little-endian bytes

struct BinaryWriter {
    var data = Data()

    mutating func bytes(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }
    mutating func uint32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    mutating func uint64(_ value: UInt64) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

    mutating func string(_ value: String) {
        let utf8 = Array(value.utf8)
        uint32(UInt32(utf8.count))
        bytes(utf8)
    }
}

struct BinaryReader {
    private let storage: [UInt8]
    private var offset = 0

    init(_ data: Data) { storage = [UInt8](data) }

    var isAtEnd: Bool { offset == storage.count }

    mutating func bytes(_ count: Int) -> [UInt8]? {
        guard count >= 0, count <= storage.count - offset else { return nil }
        defer { offset += count }
        return Array(storage[offset..<offset + count])
    }

    mutating func uint32() -> UInt32? {
        bytes(4).map { b in b.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) } }
    }

    mutating func uint64() -> UInt64? {
        bytes(8).map { b in b.enumerated().reduce(UInt64(0)) { $0 | UInt64($1.element) << (8 * UInt64($1.offset)) } }
    }

    mutating func string() -> String? {
        guard let count = uint32(), let utf8 = bytes(Int(count)) else { return nil }
        return String(bytes: utf8, encoding: .utf8)
    }
}
