import Foundation
import Testing
@testable import BrowserCore

@Suite struct AddressInputTests {
    @Test(arguments: [
        ("apple.com", "https://apple.com"),
        ("github.com/Saissaken/koru", "https://github.com/Saissaken/koru"),
        ("https://example.com/a?b=c", "https://example.com/a?b=c"),
        ("HTTP://Example.com", "HTTP://Example.com"),
        ("localhost:3000", "http://localhost:3000"),
        ("localhost", "http://localhost"),
        ("192.168.0.1/admin", "http://192.168.0.1/admin"),
        ("printer.local", "http://printer.local"),
        ("sub.domain.co.uk", "https://sub.domain.co.uk"),
        ("  apple.com  ", "https://apple.com"),
        ("about:blank", "about:blank"),
    ])
    func addresses(input: String, expected: String) {
        #expect(AddressInput.resolve(input) == .url(URL(string: expected)!))
    }

    @Test(arguments: ["swift concurrency", "hello", "c++", "1.5", "what is apple.com", "-bad.com"])
    func searches(input: String) {
        #expect(AddressInput.resolve(input) == .search(input))
    }

    @Test func emptyIsNothing() {
        #expect(AddressInput.resolve("   ") == nil)
    }

    @Test func searchURLEncodesQuery() {
        let url = SearchEngine.google.url(for: "c++ & rust")
        #expect(url?.absoluteString == "https://www.google.com/search?q=c%2B%2B%20%26%20rust")
    }

    @Test(arguments: [
        ("https://www.apple.com/", "apple.com"),
        ("https://github.com/Saissaken/koru?tab=readme#top", "github.com/Saissaken/koru"),
        ("http://localhost:8080/docs", "localhost/docs"),
        ("about:blank", "about:blank"),
    ])
    func displaysHostAndPath(address: String, shown: String) throws {
        #expect(AddressInput.display(try #require(URL(string: address))) == shown)
    }

    @Test func urlForTextUsesEngine() {
        #expect(AddressInput.url(for: "hello world", searchEngine: .duckDuckGo)?.absoluteString == "https://duckduckgo.com/?q=hello%20world")
        #expect(AddressInput.url(for: "apple.com", searchEngine: .google)?.absoluteString == "https://apple.com")
    }

    /// FUZZ-10: a pasted line break and byte order mark was searched for, and the engine got an empty query.
    @Test func invisibleCharactersAloneAreNothing() {
        #expect(AddressInput.resolve("\r\n\u{FEFF}") == nil)
        #expect(AddressInput.resolve("\u{200B} \u{2060}\u{200D}") == nil)
        #expect(AddressInput.resolve("\u{FEFF}hello\u{200B}") == .search("hello"))
        #expect(AddressInput.resolve("\u{FEFF}apple.com") == .url(URL(string: "https://apple.com")!))
    }
}
