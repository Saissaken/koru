import Foundation

/// Reads and writes one Codable value as a JSON file.
/// Writes are atomic. A file that can't be read is moved aside, never overwritten.
public struct JSONFileStore<Value: Codable>: Sendable {
    public let url: URL
    /// Indented, for files people may read. Hot files that are saved often turn it off.
    public let prettyPrinted: Bool

    public init(url: URL, prettyPrinted: Bool = true) {
        self.url = url
        self.prettyPrinted = prettyPrinted
    }

    public func load() -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try Self.decoder().decode(Value.self, from: data)
        } catch {
            setAside()
            return nil
        }
    }

    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(value).write(to: url, options: .atomic)
    }

    /// The bytes `save` would write, for writing them elsewhere (see `BackgroundFileWriter`).
    public func encode(_ value: Value) throws -> Data {
        try encoder().encode(value)
    }

    /// Copies the file next to itself as `<name>.unreadable-<time>.json`, leaving it in place: for a
    /// file that loaded but lost entries this version can't read, before it's saved over.
    public func keepCopy() {
        try? FileManager.default.copyItem(at: url, to: asideURL())
    }

    private func asideURL() -> URL {
        let stamp = Int(Date().timeIntervalSince1970)
        return url.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
    }

    private func setAside() {
        try? FileManager.default.moveItem(at: url, to: asideURL())
    }

    private func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = prettyPrinted ? [.prettyPrinted, .sortedKeys] : []
        // Default date encoding (a Double) round-trips exactly; ISO 8601 drops sub-seconds.
        return e
    }

    private static func decoder() -> JSONDecoder {
        JSONDecoder()
    }
}
