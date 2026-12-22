import Foundation

/// Reads and writes one Codable value as a JSON file.
/// Writes are atomic. A file that can't be read is moved aside, never overwritten.
/// A `VersionedFile` value is saved with its `schemaVersion` and migrated when read (`SavedFileSchema`).
public struct JSONFileStore<Value: Codable>: Sendable {
    public let url: URL
    /// Indented, for files people may read. Hot files that are saved often turn it off.
    public let prettyPrinted: Bool
    /// Nil for values that aren't a `VersionedFile`: those files are read and written as they are.
    public let schema: SavedFileSchema?

    public init(url: URL, prettyPrinted: Bool = true) {
        self.url = url
        self.prettyPrinted = prettyPrinted
        schema = (Value.self as? any VersionedFile.Type)?.fileSchema
    }

    public func load() -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return try decode(Data(contentsOf: url))
        } catch {
            SaveProblems.shared.report(.setAside, url, error)
            setAside()
            return nil
        }
    }

    /// Like `load()`, but a change still queued on `writer` for this file wins over the file on
    /// disk, so reading right after `save(_:with:)` gets what was saved.
    public func load(with writer: BackgroundFileWriter) -> Value? {
        switch writer.pendingChange(for: url) {
        case .write(let data): (try? decode(data)) ?? load()
        case .remove: nil
        case nil: load()
        }
    }

    private func decode(_ data: Data) throws -> Value {
        guard let schema else { return try Self.decoder().decode(Value.self, from: data) }
        let saved = try Self.decoder().decode(VersionedValue<Value>.self, from: data)
        if let value = saved.value {
            // Saved by a newer Koru: this one may drop what it doesn't know, so keep the file as it was.
            if saved.version > schema.version { keepCopy() }
            return value
        }
        return try Self.decoder().decode(Value.self, from: schema.migrated(data, from: saved.version))
    }

    /// Encodes `value` here and queues the bytes on `writer`, so the file is written off the main
    /// thread (and on quit, by `BackgroundFileWriter.flush()`).
    public func save(_ value: Value, with writer: BackgroundFileWriter) {
        do {
            try writer.write(encode(value), to: url)
        } catch {
            SaveProblems.shared.report(.encode, url, error)
        }
    }

    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encode(value).write(to: url, options: .atomic)
    }

    /// The bytes `save` would write, for writing them elsewhere (see `BackgroundFileWriter`).
    public func encode(_ value: Value) throws -> Data {
        guard let schema else { return try encoder().encode(value) }
        return try encoder().encode(VersionedValue(value: value, version: schema.version))
    }

    /// Copies the file next to itself as `<name>.unreadable-<time>.json`, leaving it in place: for a
    /// file that loaded but lost entries this version can't read, before it's saved over.
    public func keepCopy() {
        SaveProblems.shared.report(.keptCopy, url)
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
