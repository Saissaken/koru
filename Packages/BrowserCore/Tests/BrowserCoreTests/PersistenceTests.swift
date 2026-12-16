import Foundation
import Testing
@testable import BrowserCore

@Suite struct PersistenceTests {
    func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("browsercore-\(UUID().uuidString)")
            .appendingPathComponent("Value.json")
    }

    @Test func roundTrip() throws {
        let store = JSONFileStore<TabList>(url: tempURL())
        var list = TabList()
        list.open(Tab(url: URL(string: "https://apple.com"), title: "Apple"))
        try store.save(list)
        #expect(store.load() == list)
    }

    @Test func missingFileLoadsNil() {
        #expect(JSONFileStore<TabList>(url: tempURL()).load() == nil)
    }

    @Test func unreadableFileIsSetAsideNotDeleted() throws {
        let url = tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: url)
        #expect(JSONFileStore<TabList>(url: url).load() == nil)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        #expect(siblings.contains { $0.hasPrefix("Value.unreadable-") })
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func settingsDecodeWithMissingAndUnknownKeys() throws {
        let json = Data(#"{"sidebarPosition":"trailing","somethingNew":1,"updateChannel":"weird"}"#.utf8)
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: json)
        #expect(settings.sidebarPosition == .trailing)
        #expect(settings.isSidebarVisible)
        #expect(settings.searchEngine == .google)
        #expect(settings.updateChannel == .stable)
        #expect(settings.confirmsQuit)
        #expect(settings.swipesBetweenPages)
    }

    @Test func quitAndSwipeSettingsRoundTrip() throws {
        var settings = BrowserSettings()
        settings.confirmsQuit = false
        settings.swipesBetweenPages = false
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(!decoded.confirmsQuit)
        #expect(!decoded.swipesBetweenPages)
    }
}
