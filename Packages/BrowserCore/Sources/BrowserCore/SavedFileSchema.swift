import Foundation

/// A value saved by `JSONFileStore` with a `schemaVersion` field, so a later Koru can tell an old
/// file from a new one and migrate it. A file without the field is version 1.
/// The value must encode as a JSON object.
public protocol VersionedFile: Codable {
    static var fileSchema: SavedFileSchema { get }
}

extension VersionedFile {
    public static var fileSchema: SavedFileSchema { .first }
}

/// A saved file's current version and how to bring an older file up to it.
public struct SavedFileSchema: Sendable {
    /// Changes the decoded JSON object of a version-n file into version n + 1.
    public typealias Migration = @Sendable (inout [String: Any]) throws -> Void

    public let version: Int
    /// `migrations[n]` turns version n into version n + 1. A missing step changes nothing.
    public let migrations: [Int: Migration]

    public init(version: Int = 1, migrations: [Int: Migration] = [:]) {
        self.version = version
        self.migrations = migrations
    }

    /// Every file starts here.
    public static let first = SavedFileSchema()

    /// The file's JSON brought from `saved` up to `version`, one step at a time.
    public func migrated(_ data: Data, from saved: Int) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "A versioned file must hold a JSON object."))
        }
        for step in max(saved, 1)..<max(saved, version) { try migrations[step]?(&object) }
        object[VersionedValueKey.schemaVersion.rawValue] = version
        return try JSONSerialization.data(withJSONObject: object)
    }
}

enum VersionedValueKey: String, CodingKey { case schemaVersion }

/// A value with its `schemaVersion` next to its own fields, in one JSON object. Decoding leaves
/// `value` nil when the file is older than the current version, so the caller migrates it first.
struct VersionedValue<Value: Codable>: Codable {
    let value: Value?
    let version: Int

    init(value: Value, version: Int) {
        self.value = value
        self.version = version
    }

    init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: VersionedValueKey.self)
        // Versions start at 1. A lower one would run the migrations from there, one step at a time:
        // from Int.min, about 10^19 steps, and Koru would hang at launch (DATA2-3).
        version = max(1, (try? keys.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1)
        let current = (Value.self as? any VersionedFile.Type)?.fileSchema.version ?? 1
        if version < current {
            value = nil
        } else {
            value = try Value(from: decoder)
        }
    }

    func encode(to encoder: Encoder) throws {
        try value?.encode(to: encoder)
        var keys = encoder.container(keyedBy: VersionedValueKey.self)
        try keys.encode(version, forKey: .schemaVersion)
    }
}

// Files saved with a schema version. Values saved as a list or a dictionary stay as they are.
extension ProfileList: VersionedFile {}
extension BrowserSettings: VersionedFile {}
extension AgentAccess: VersionedFile {}
extension SiteProfileRules: VersionedFile {}
extension Shortcuts: VersionedFile {}
extension SharedSignIns: VersionedFile {}
extension ProfileLibrary: VersionedFile {}
extension SitePermissionStore: VersionedFile {}
extension SiteZoomStore: VersionedFile {}
extension TabArchive: VersionedFile {}
extension ContainerList: VersionedFile {}
extension SiteSearches: VersionedFile {}
extension RecentlyClosedTabs: VersionedFile {}
extension BrowsingHistory: VersionedFile {}
extension DownloadList: VersionedFile {}
extension ImportOfferState: VersionedFile {}
extension PageWatchList: VersionedFile {}
extension CrashReportLog: VersionedFile {}
