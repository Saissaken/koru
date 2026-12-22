import Foundation
import Testing
@testable import BrowserCore

/// `list` as a version 1 Session.json kept it: one selection, at the top level.
func versionOneObject(_ list: TabList) throws -> [String: Any] {
    var object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(list)) as? [String: Any])
    let windows = try #require(object.removeValue(forKey: "windows") as? [[String: Any]])
    let first = try #require(windows.first { $0["window"] as? Int == 0 })
    for key in ["selectedID", "split", "recentIDs"] { object[key] = first[key] }
    return object
}

/// Two windows on one profile (AR-08): each keeps its own selected tab, split and recent tabs.
@Suite struct WindowSelectionTests {
    let t0 = Date(timeIntervalSince1970: 0)

    /// Four tabs a, b, c, d opened in order; d is selected and used last, c before it.
    func fourTabs() -> (TabList, [Tab.ID]) {
        var list = TabList()
        let ids = (0..<4).map { list.open(Tab(), at: t0.addingTimeInterval(Double($0))) }
        return (list, ids)
    }

    func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("windows-\(UUID().uuidString)")
            .appendingPathComponent("Session.json")
    }

    @Test func aNewWindowStartsOnTheLatestTabNoWindowShows() {
        let (start, ids) = fourTabs()
        var list = start
        list.activate(window: 1)
        #expect(list.activeWindow == 1)
        #expect(list.selectedID == ids[2])
        #expect(list.windowNumbers == [0, 1])
    }

    @Test func eachWindowKeepsItsSelectionAndSplit() {
        let (start, ids) = fourTabs()
        var list = start
        list.openSplit(with: ids[0])
        list.activate(window: 1)
        list.select(ids[1], at: t0.addingTimeInterval(10))
        #expect(list.split == nil)
        #expect(list.visibleIDs == [ids[1]])
        let behind = list.seen(fromWindow: 0)
        #expect(behind.selectedID == ids[3])
        #expect(behind.visibleIDs == [ids[3], ids[0]])
        #expect(list.visibleInEveryWindow == Set([ids[0], ids[1], ids[3]]))
        list.activate(window: 0)
        #expect(list.selectedID == ids[3])
        #expect(list.split?.ids == [ids[3], ids[0]])
        #expect(list.seen(fromWindow: 1).selectedID == ids[1])
    }

    @Test func closingATabAnotherWindowShowsMovesThatWindowOn() {
        let (start, ids) = fourTabs()
        var list = start
        list.activate(window: 1)
        list.select(ids[1], at: t0.addingTimeInterval(10))
        list.select(ids[0], at: t0.addingTimeInterval(11))
        list.activate(window: 0)
        list.close(ids[0])
        #expect(list.selectedID == ids[3])
        #expect(list.seen(fromWindow: 1).selectedID == ids[1])
    }

    @Test func aWindowLeavingDropsItsSelection() {
        let (start, ids) = fourTabs()
        var list = start
        list.activate(window: 1)
        list.select(ids[0], at: t0.addingTimeInterval(10))
        list.windowLeft(0, remaining: [1])
        #expect(list.windowNumbers == [1])
        #expect(list.selectedID == ids[0])
        // The last window to leave leaves its selection as window 0's, for the next window.
        list.windowLeft(1, remaining: [])
        #expect(list.windowNumbers == [0])
        #expect(list.activeWindow == 0)
        #expect(list.selectedID == ids[0])
    }

    @Test func everyWindowIsSavedAndReadBack() throws {
        let (start, ids) = fourTabs()
        var list = start
        list.activate(window: 1)
        list.select(ids[0], at: t0.addingTimeInterval(10))
        list.openSplit(with: ids[1])
        let decoded = try JSONDecoder().decode(TabList.self, from: JSONEncoder().encode(list))
        #expect(decoded.seen(fromWindow: 1).split?.ids == [ids[0], ids[1]])
        #expect(decoded.seen(fromWindow: 0).selectedID == ids[3])
        #expect(decoded.activeWindow == 0)
    }

    @Test func versionOneSelectionBecomesWindowZeros() throws {
        let (start, ids) = fourTabs()
        var list = start
        list.select(ids[1], at: t0.addingTimeInterval(10))
        list.openSplit(with: ids[2])
        let url = tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: versionOneObject(list)).write(to: url)
        let store = JSONFileStore<TabList>(url: url, prettyPrinted: false)
        let loaded = try #require(store.load())
        #expect(loaded.windowNumbers == [0])
        #expect(loaded.selectedID == ids[1])
        #expect(loaded.split?.ids == [ids[1], ids[2]])
        #expect(loaded.recentlyUsedIDs == list.recentlyUsedIDs)
        try store.save(loaded)
        let saved = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(saved["schemaVersion"] as? Int == 2)
        #expect(saved["selectedID"] == nil)
        let windows = try #require(saved["windows"] as? [[String: Any]])
        #expect(windows.count == 1)
        #expect(windows.first?["selectedID"] as? String == ids[1].uuidString)
    }

    @Test func aBackupWithOneSelectionStillReads() throws {
        let (start, ids) = fourTabs()
        var list = start
        list.select(ids[0], at: t0.addingTimeInterval(10))
        let old = try JSONSerialization.data(withJSONObject: versionOneObject(list))
        let decoded = try JSONDecoder().decode(TabList.self, from: old)
        #expect(decoded == list)
    }
}
