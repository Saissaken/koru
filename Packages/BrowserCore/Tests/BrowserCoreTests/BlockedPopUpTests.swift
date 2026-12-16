import Foundation
import Testing
@testable import BrowserCore

struct BlockedPopUpTests {
    private let tab = UUID()
    private let other = UUID()

    @Test func keepsWebAddressesNewestFirst() throws {
        var list = BlockedPopUpList()
        let first = try #require(URL(string: "https://pay.example/checkout"))
        let second = try #require(URL(string: "http://ads.example/"))
        #expect(list.add(first, tab: tab, pageSite: "shop.example"))
        #expect(list.add(second, tab: tab, pageSite: "shop.example"))
        #expect(list.blocked(in: tab) == [second, first])
        #expect(list.blocked(in: other).isEmpty)
    }

    @Test func refusesWhatCantBeOpenedLater() throws {
        var list = BlockedPopUpList()
        for text in ["about:blank", "javascript:alert(1)", "file:///etc/passwd", "data:text/html,hi", "https://user:secret@bank.example/"] {
            let url = try #require(URL(string: text))
            #expect(!list.add(url, tab: tab, pageSite: "shop.example"), "\(text) is not kept")
        }
        let long = try #require(URL(string: "https://example.com/?q=" + String(repeating: "a", count: BlockedPopUpList.maxURLLength)))
        #expect(!list.add(long, tab: tab, pageSite: "example.com"))
        #expect(list.entries.isEmpty)
    }

    @Test func theSameAddressMovesToTheTopAndTheListStaysShort() throws {
        var list = BlockedPopUpList()
        let urls = try (0..<8).map { try #require(URL(string: "https://example.com/\($0)")) }
        for url in urls { list.add(url, tab: tab, pageSite: "example.com") }
        #expect(list.blocked(in: tab) == Array(urls.suffix(BlockedPopUpList.limitPerTab).reversed()))
        list.add(urls[4], tab: tab, pageSite: "example.com")
        #expect(list.blocked(in: tab).first == urls[4])
        #expect(list.blocked(in: tab).count == BlockedPopUpList.limitPerTab)
    }

    @Test func openingTakesItOut() throws {
        var list = BlockedPopUpList()
        let first = try #require(URL(string: "https://example.com/a"))
        let second = try #require(URL(string: "https://example.com/b"))
        list.add(first, tab: tab, pageSite: "example.com")
        list.add(second, tab: tab, pageSite: "example.com")
        #expect(list.take(nil, in: other) == nil)
        #expect(list.take(first, in: tab) == first)
        #expect(list.take(first, in: tab) == nil, "only once")
        #expect(list.take(nil, in: tab) == second, "the newest by default")
        #expect(list.entries.isEmpty)
    }

    @Test func leavingTheSiteOrClosingForgetsThem() throws {
        var list = BlockedPopUpList()
        let url = try #require(URL(string: "https://example.com/a"))
        list.add(url, tab: tab, pageSite: "example.com")
        list.add(url, tab: other, pageSite: "example.com")
        #expect(!list.leave(tab, to: "example.com"), "another page of the same site keeps them")
        #expect(list.leave(tab, to: "news.example"))
        #expect(list.blocked(in: tab).isEmpty)
        #expect(list.leave(other, to: nil))
        #expect(list.entries.isEmpty)
    }
}

struct FileAcceptFilterTests {
    @Test func readsTypesWildcardsAndExtensions() {
        let kinds = FileAcceptFilter.kinds(mimeTypes: ["image/*", "Application/PDF", " "], fileExtensions: [".DOCX", "csv", ".docx"])
        #expect(kinds == [.anyOf("image"), .mimeType("application/pdf"), .fileExtension("docx"), .fileExtension("csv")])
    }

    @Test func nothingOrSomethingUnknownMeansAnyFile() {
        #expect(FileAcceptFilter.kinds(mimeTypes: [], fileExtensions: []) == nil)
        #expect(FileAcceptFilter.kinds(mimeTypes: ["text/*"], fileExtensions: []) == nil, "no single type covers every text file")
        #expect(FileAcceptFilter.kinds(mimeTypes: ["pdf"], fileExtensions: []) == nil)
        #expect(FileAcceptFilter.kinds(mimeTypes: ["image/png"], fileExtensions: ["tar/gz"]) == nil)
    }
}
