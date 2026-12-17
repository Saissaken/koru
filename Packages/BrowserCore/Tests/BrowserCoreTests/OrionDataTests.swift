import Foundation
import Testing
@testable import BrowserCore

@Suite struct OrionDataTests {
    private func plist(_ value: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
    }

    @Test func bookmarksKeepFoldersAndOrder() throws {
        let items: [String: [String: Any]] = [
            "f1": ["id": "f1", "title": "Work", "type": "folder", "index": 1],
            "f2": ["id": "f2", "title": "Recipes", "type": "folder", "index": 0],
            "b1": ["id": "b1", "title": "Docs", "type": "bookmark", "url": "https://docs.example/", "parentId": "f1", "index": 0],
            "b2": ["id": "b2", "title": "Bread", "type": "bookmark", "url": "https://bread.example/", "parentId": "f2", "index": 0],
            "b3": ["id": "b3", "title": "", "type": "bookmark", "url": "https://top.example/", "index": 2],
            "b4": ["id": "b4", "title": "Script", "type": "bookmark", "url": "javascript:void(0)"],
        ]
        let data = try plist(items)
        let pages = try OrionData.bookmarks(plist: data)
        #expect(pages.map(\.title) == ["Bread", "Docs", "top.example"])
        #expect(pages.map(\.folder) == [["Recipes"], ["Work"], []])
    }

    @Test func flatBookmarksWithoutFolders() throws {
        let data = try plist(["a": ["title": "A", "type": "bookmark", "url": "https://a.example/"],
                              "b": ["title": "B", "type": "bookmark", "url": "https://b.example/"]])
        #expect(try OrionData.bookmarks(plist: data).map(\.title) == ["A", "B"])
        #expect(throws: (any Error).self) { try OrionData.bookmarks(plist: Data("nope".utf8)) }
        let list: [[String: Any]] = (0..<12).map { ["title": "\($0)", "url": "https://site\($0).example/"] }
        #expect(try OrionData.bookmarks(plist: plist(list)).map(\.title) == (0..<12).map { "\($0)" })
    }

    @Test func readingListUrlsMayBeNested() throws {
        let items: [[String: Any]] = [["id": "1", "title": "Later", "type": "page", "url": ["relative": "https://later.example/"]],
                                      ["id": "2", "title": "Plain", "url": "https://plain.example/"]]
        let data = try plist(items)
        let pages = try OrionData.readingList(plist: data)
        #expect(pages.map(\.title) == ["Later", "Plain"])
        #expect(pages.allSatisfy { $0.folder == ["Reading List"] })
    }

    @Test func visitTimesInAnyUnit() {
        let moment = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(OrionData.date(1_700_000_000) == moment)
        #expect(OrionData.date(1_700_000_000_000) == moment)
        #expect(OrionData.date(1_700_000_000_000_000) == moment)
        #expect(OrionData.date(moment.timeIntervalSinceReferenceDate) == moment)
        #expect(OrionData.date(0) == nil)
        #expect(OrionData.historyEntry(url: "https://example.com/", title: nil, visitCount: 3, lastVisit: 1_700_000_000)?.visitCount == 3)
    }

    @Test func orionIsItsOwnKind() {
        #expect(!ImportSource.orion.isChromium && !ImportSource.orion.isFirefox)
        #expect(ImportSource.orion.keychainService == nil)
        #expect(ImportSource(argument: "orion") == .orion)
    }
}
