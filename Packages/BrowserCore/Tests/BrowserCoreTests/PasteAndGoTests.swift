import Foundation
import Testing
@testable import BrowserCore

@Suite struct PasteAndGoTests {
    @Test(arguments: [
        ("  https://example.com/a?b=c \n", "https://example.com/a?b=c"),
        ("apple.com", "https://apple.com"),
        ("localhost:3000", "http://localhost:3000"),
        // As an email or a document pastes it: in brackets and wrapped over lines.
        ("<https://example.com/very/long\n/path>", "https://example.com/very/long/path"),
    ])
    func opens(clipboard: String, address: String) {
        #expect(PasteAndGo.target(from: clipboard) == .url(URL(string: address)!))
    }

    @Test(arguments: [
        ("best   coffee\nin\tBuenos Aires", "best coffee in Buenos Aires"),
        ("\"an exact phrase\"", "\"an exact phrase\""),
        // An address followed by words is a search, not a broken address.
        ("https://example.com\nCheck this out", "https://example.com Check this out"),
        ("https://a.com is down again", "https://a.com is down again"),
        // Only web addresses open: a page can put anything on the clipboard.
        ("data:text/html,<h1>hi</h1>", "data:text/html,<h1>hi</h1>"),
        ("file:///etc/hosts", "file:///etc/hosts"),
    ])
    func searches(clipboard: String, query: String) {
        #expect(PasteAndGo.target(from: clipboard) == .search(query))
    }

    @Test func nothingToOpen() {
        #expect(PasteAndGo.target(from: nil) == nil)
        #expect(PasteAndGo.target(from: " \n\t") == nil)
        #expect(PasteAndGo.target(from: String(repeating: "a", count: PasteAndGo.maxLength + 1)) == nil)
        #expect(PasteAndGo.target(from: String(repeating: "a", count: PasteAndGo.maxLength)) != nil)
    }
}
