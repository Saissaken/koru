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

    public init(url: URL, title: String, similarity: Float, zScore: Float) {
        self.url = url
        self.title = title
        self.similarity = similarity
        self.zScore = zScore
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
    public mutating func upsert(_ url: URL, title: String, vector: [Float], contentHash: UInt64, at date: Date = Date()) {
        guard vector.count == dimension, dimension > 0, let packed = Self.quantize(vector) else { return }
        let (quantized, scale) = packed
        let entry = Entry(url: url, title: title, contentHash: contentHash, indexedAt: date, scale: scale)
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

    /// The closest pages to a query vector, best first.
    public func search(_ query: [Float], limit: Int = 10, minSimilarity: Float = -1) -> [SemanticHit] {
        guard query.count == dimension, !entries.isEmpty, limit > 0, let packed = Self.quantize(query) else { return [] }
        let (q, qScale) = packed
        var scores = [Float](repeating: 0, count: entries.count)
        q.withUnsafeBufferPointer { qp in
            vectors.withUnsafeBufferPointer { vp in
                for i in 0..<entries.count {
                    var dot: Int32 = 0
                    let base = i * dimension
                    for j in 0..<dimension { dot &+= Int32(qp[j]) &* Int32(vp[base + j]) }
                    scores[i] = Float(dot) * qScale * entries[i].scale
                }
            }
        }
        let (mean, deviation) = Self.meanAndDeviation(scores)
        let best = scores.indices
            .filter { scores[$0] >= minSimilarity }
            .sorted { scores[$0] > scores[$1] }
            .prefix(limit)
            .map { (index: $0, score: scores[$0]) }
        return best.map { item in
            let entry = entries[item.index]
            let z = deviation > 0.0001 ? (item.score - mean) / deviation : 0
            return SemanticHit(url: entry.url, title: entry.title, similarity: item.score, zScore: z)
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
    static let formatVersion: UInt8 = 1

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
                  let hash = r.uint64(), let date = r.uint64(), let scale = r.uint32(), let vector = r.bytes(dimension)
            else { return nil }
            guard positions[url] == nil else { continue }
            positions[url] = entries.count
            entries.append(Entry(url: url, title: title, contentHash: hash,
                                 indexedAt: Date(timeIntervalSinceReferenceDate: Double(bitPattern: date)), scale: Float(bitPattern: scale)))
            vectors.append(contentsOf: vector.map { Int8(bitPattern: $0) })
        }
        guard r.isAtEnd else { return nil }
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
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).bin")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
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
