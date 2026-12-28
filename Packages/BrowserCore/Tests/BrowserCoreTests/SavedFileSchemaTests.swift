import Foundation
import Testing
@testable import BrowserCore

/// A file at version 2 that renamed `title` (version 1) to `name`.
private struct RenamedField: VersionedFile, Equatable {
    var name: String

    static let fileSchema = SavedFileSchema(version: 2, migrations: [
        1: { object in object["name"] = object.removeValue(forKey: "title") },
    ])
}

/// Saved files carry a schema version; older ones are migrated, newer ones are kept as they were.
@Suite struct SavedFileSchemaTests {
    func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("schema-\(UUID().uuidString)")
            .appendingPathComponent("Value.json")
    }

    func write(_ json: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url)
    }

    func siblings(of url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    }

    @Test func savedFilesCarryTheirVersion() throws {
        let store = JSONFileStore<ProfileList>(url: tempURL())
        #expect(store.schema?.version == 1)
        let list = ProfileList()
        try store.save(list)
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: store.url)) as? [String: Any])
        #expect(object["schemaVersion"] as? Int == 1)
        #expect(store.load() == list)
    }

    @Test func listsAndDictionariesStayUnversioned() throws {
        let store = JSONFileStore<[String]>(url: tempURL(), prettyPrinted: false)
        #expect(store.schema == nil)
        try store.save(["a"])
        #expect(try Data(contentsOf: store.url) == JSONEncoder().encode(["a"]))
        #expect(store.load() == ["a"])
    }

    @Test func aFileWithoutVersionIsVersionOne() throws {
        let url = tempURL()
        try write(#"{"title":"Old"}"#, to: url)
        #expect(JSONFileStore<RenamedField>(url: url).load() == RenamedField(name: "Old"))
        // Files saved before versions existed load as they always did.
        let settings = tempURL()
        try write(#"{"sidebarPosition":"trailing"}"#, to: settings)
        #expect(JSONFileStore<BrowserSettings>(url: settings).load()?.sidebarPosition == .trailing)
    }

    @Test func olderVersionsAreMigrated() throws {
        let url = tempURL()
        try write(#"{"schemaVersion":1,"title":"Old"}"#, to: url)
        let store = JSONFileStore<RenamedField>(url: url)
        #expect(store.load() == RenamedField(name: "Old"))
        try store.save(RenamedField(name: "New"))
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(object["schemaVersion"] as? Int == 2)
        #expect(store.load() == RenamedField(name: "New"))
    }

    @Test func aNewerFileIsReadAndKeptAsItWas() throws {
        let url = tempURL()
        try write(#"{"schemaVersion":3,"name":"Future","more":true}"#, to: url)
        #expect(JSONFileStore<RenamedField>(url: url).load() == RenamedField(name: "Future"))
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(try siblings(of: url).contains { $0.hasPrefix("Value.unreadable-") })
    }

    /// DATA2-3: a version below 1 counts as 1, so a hostile file can't make the migrations run
    /// from Int.min, which hung Koru at launch.
    @Test func aVersionBelowOneIsVersionOne() throws {
        for version in [Int.min, -1_000_000_000_000, -1, 0] {
            let url = tempURL()
            try write(#"{"schemaVersion":\#(version),"title":"Old"}"#, to: url)
            #expect(JSONFileStore<RenamedField>(url: url).load() == RenamedField(name: "Old"), "schemaVersion \(version)")
        }
        let schema = RenamedField.fileSchema
        let migrated = try schema.migrated(Data(#"{"title":"Old"}"#.utf8), from: Int.min)
        let object = try #require(JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["name"] as? String == "Old" && object["schemaVersion"] as? Int == 2)
    }

    @Test func anUnreadableProfileListIsSetAsideNotReplaced() throws {
        let url = tempURL()
        let damaged = #"{"schemaVersion":1,"profiles":[{"name":"No id"}]}"#
        try write(damaged, to: url)
        #expect(JSONFileStore<ProfileList>(url: url).load() == nil)
        let aside = try #require(try siblings(of: url).first { $0.hasPrefix("Value.unreadable-") })
        let kept = try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent(aside))
        #expect(kept == Data(damaged.utf8))
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func savingWithTheWriterQueuesTheVersionedBytes() throws {
        let writer = BackgroundFileWriter(label: "schema-test")
        let store = JSONFileStore<SiteZoomStore>(url: tempURL())
        store.save(SiteZoomStore(), with: writer)
        writer.flush()
        #expect(try Data(contentsOf: store.url) == store.encode(SiteZoomStore()))
        #expect(store.load() == SiteZoomStore())
    }
}
