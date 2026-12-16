import Foundation
import Testing
@testable import BrowserCore

/// Builds Safari files byte by byte, so the parsers are tested without a Mac.
private enum SafariFixture {
    struct Cookie {
        var domain: String
        var name: String
        var path: String
        var value: String
        var flags: UInt32
        var expiry: Double
    }

    static func littleEndian<T: FixedWidthInteger>(_ value: T) -> [UInt8] {
        (0..<(T.bitWidth / 8)).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
    }

    static func bigEndian(_ value: UInt32) -> [UInt8] { littleEndian(value).reversed() }

    static func record(_ cookie: Cookie) -> [UInt8] {
        let headerSize = 56
        var strings: [UInt8] = []
        var offsets: [UInt32] = []
        for text in [cookie.domain, cookie.name, cookie.path, cookie.value] {
            offsets.append(UInt32(headerSize + strings.count))
            strings += Array(text.utf8) + [0]
        }
        var bytes = littleEndian(UInt32(headerSize + strings.count)) + littleEndian(UInt32(0))
        bytes += littleEndian(cookie.flags) + littleEndian(UInt32(0))
        bytes += offsets.flatMap { littleEndian($0) }
        bytes += [UInt8](repeating: 0, count: 8)
        bytes += littleEndian(cookie.expiry.bitPattern) + littleEndian(Double(700_000_000).bitPattern)
        return bytes + strings
    }

    /// A cookie file with one page holding `cookies`.
    static func binaryCookies(_ cookies: [Cookie]) -> [UInt8] {
        let records = cookies.map(record)
        var page = bigEndian(0x100) + littleEndian(UInt32(records.count))
        var offset = 8 + 4 * records.count + 4
        for record in records {
            page += littleEndian(UInt32(offset))
            offset += record.count
        }
        page += [0, 0, 0, 0]
        page += records.flatMap { $0 }
        return Array("cook".utf8) + bigEndian(1) + bigEndian(UInt32(page.count)) + page
    }

    static let twoCookies = binaryCookies([
        Cookie(domain: ".example.com", name: "session", path: "/", value: "abc123", flags: 5, expiry: 800_000_000),
        Cookie(domain: "news.example.org", name: "theme", path: "/app", value: "dark", flags: 0, expiry: 900_000_000),
    ])
}

@Suite struct SafariImportTests {
    @Test func readsCookies() throws {
        let cookies = try SafariData.cookies(binaryCookies: Data(SafariFixture.twoCookies))
        #expect(cookies.count == 2)
        let first = try #require(cookies.first)
        #expect(first.domain == ".example.com")
        #expect(first.site == "example.com")
        #expect(first.name == "session")
        #expect(first.value == "abc123")
        #expect(first.path == "/")
        #expect(first.isSecure)
        #expect(first.isHTTPOnly)
        #expect(first.sameSite == nil)
        #expect(first.expires == Date(timeIntervalSinceReferenceDate: 800_000_000))
        let second = try #require(cookies.last)
        #expect(second.domain == "news.example.org")
        #expect(second.path == "/app")
        #expect(!second.isSecure)
        #expect(!second.isHTTPOnly)
        #expect(second.expires == Date(timeIntervalSinceReferenceDate: 900_000_000))
    }

    @Test func readsSecureAndHTTPOnlyFlagsApart() throws {
        let file = SafariFixture.binaryCookies([
            .init(domain: "a.example", name: "s", path: "/", value: "1", flags: 1, expiry: 800_000_000),
            .init(domain: "b.example", name: "h", path: "/", value: "2", flags: 4, expiry: 800_000_000),
        ])
        let cookies = try SafariData.cookies(binaryCookies: Data(file))
        #expect(cookies.map(\.isSecure) == [true, false])
        #expect(cookies.map(\.isHTTPOnly) == [false, true])
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: SafariData.ParseError.notBinaryCookies) {
            try SafariData.cookies(binaryCookies: Data("not a cookie file".utf8))
        }
        #expect(throws: SafariData.ParseError.notBinaryCookies) {
            try SafariData.cookies(binaryCookies: Data())
        }
    }

    @Test func truncatedFileNeverCrashes() {
        let file = SafariFixture.twoCookies
        for length in 0..<file.count {
            let cookies = (try? SafariData.cookies(binaryCookies: Data(file.prefix(length)))) ?? []
            #expect(cookies.isEmpty, "cut at \(length)")
        }
    }

    @Test func skipsCookieWithOffsetOutsideTheFile() throws {
        var file = SafariFixture.twoCookies
        // The first cookie's start, in the page's offset table, now points far past the end.
        let firstOffset = 4 + 4 + 4 + 8
        file.replaceSubrange(firstOffset..<(firstOffset + 4), with: SafariFixture.littleEndian(UInt32.max - 3))
        let cookies = try SafariData.cookies(binaryCookies: Data(file))
        #expect(cookies.map(\.name) == ["theme"])
    }

    @Test func skipsCookieWhoseStringRunsOff() throws {
        var file = SafariFixture.twoCookies
        // Zero out every NUL after the first cookie's header: its strings no longer end inside it.
        let recordStart = 12 + 8 + 2 * 4 + 4
        for index in (recordStart + 56)..<file.count where file[index] == 0 { file[index] = 0x41 }
        let cookies = (try? SafariData.cookies(binaryCookies: Data(file))) ?? []
        #expect(cookies.isEmpty)
    }

    static let bookmarksPlist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <plist version="1.0">
    <dict>
        <key>Title</key><string></string>
        <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
        <key>Children</key>
        <array>
            <dict>
                <key>Title</key><string>History</string>
                <key>WebBookmarkType</key><string>WebBookmarkTypeProxy</string>
            </dict>
            <dict>
                <key>Title</key><string>BookmarksBar</string>
                <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
                <key>Children</key>
                <array>
                    <dict>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                        <key>URLString</key><string>https://www.swift.org/</string>
                        <key>URIDictionary</key><dict><key>title</key><string>Swift</string></dict>
                    </dict>
                    <dict>
                        <key>Title</key><string>Reading</string>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
                        <key>Children</key>
                        <array>
                            <dict>
                                <key>Title</key><string>Wiki</string>
                                <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
                                <key>Children</key>
                                <array>
                                    <dict>
                                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                                        <key>URLString</key><string>https://en.wikipedia.org/wiki/Koru</string>
                                        <key>URIDictionary</key><dict><key>title</key><string>Koru</string></dict>
                                    </dict>
                                </array>
                            </dict>
                        </array>
                    </dict>
                    <dict>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                        <key>URLString</key><string>javascript:alert(1)</string>
                        <key>URIDictionary</key><dict><key>title</key><string>Bookmarklet</string></dict>
                    </dict>
                </array>
            </dict>
            <dict>
                <key>Title</key><string>BookmarksMenu</string>
                <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
                <key>Children</key>
                <array>
                    <dict>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                        <key>URLString</key><string>https://example.com/menu</string>
                        <key>URIDictionary</key><dict><key>title</key><string>Menu Page</string></dict>
                    </dict>
                </array>
            </dict>
            <dict>
                <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                <key>URLString</key><string>http://example.org/top</string>
                <key>URIDictionary</key><dict><key>title</key><string></string></dict>
            </dict>
            <dict>
                <key>Title</key><string>com.apple.ReadingList</string>
                <key>WebBookmarkType</key><string>WebBookmarkTypeList</string>
                <key>Children</key>
                <array>
                    <dict>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                        <key>URLString</key><string>https://example.com/later</string>
                        <key>URIDictionary</key><dict><key>title</key><string>Later</string></dict>
                        <key>ReadingList</key><dict><key>DateAdded</key><date>2024-01-02T03:04:05Z</date></dict>
                    </dict>
                    <dict>
                        <key>WebBookmarkType</key><string>WebBookmarkTypeLeaf</string>
                        <key>URLString</key><string>file:///Users/me/notes.html</string>
                    </dict>
                </array>
            </dict>
        </array>
    </dict>
    </plist>
    """

    @Test func readsBookmarkTree() throws {
        let pages = try SafariData.bookmarks(plist: Data(Self.bookmarksPlist.utf8))
        #expect(pages.map(\.url.absoluteString) == [
            "https://www.swift.org/",
            "https://en.wikipedia.org/wiki/Koru",
            "https://example.com/menu",
            "http://example.org/top",
            "https://example.com/later",
        ])
        #expect(pages.map(\.folder) == [
            ["Favorites"],
            ["Favorites", "Reading", "Wiki"],
            ["Bookmarks Menu"],
            [],
            ["Reading List"],
        ])
        #expect(pages.map(\.title) == ["Swift", "Koru", "Menu Page", "http://example.org/top", "Later"])
    }

    @Test func readingListKeepsWhenItWasAdded() throws {
        let pages = try SafariData.bookmarks(plist: Data(Self.bookmarksPlist.utf8))
        let later = try #require(pages.last)
        let expected = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "UTC"),
                                      year: 2024, month: 1, day: 2, hour: 3, minute: 4, second: 5).date
        #expect(later.addedAt == expected)
        #expect(pages.first?.addedAt == nil)
    }

    @Test func rejectsFilesThatAreNotBookmarks() {
        #expect(throws: SafariData.ParseError.notBookmarks) {
            try SafariData.bookmarks(plist: Data("not a plist".utf8))
        }
        let array = #"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><array/></plist>"#
        #expect(throws: SafariData.ParseError.notBookmarks) {
            try SafariData.bookmarks(plist: Data(array.utf8))
        }
    }

    @Test func historyEntryFromSafariRow() throws {
        let entry = try #require(SafariData.historyEntry(url: "https://www.swift.org/", title: "Swift", visitCount: 7, lastVisit: 750_000_000))
        #expect(entry.url == URL(string: "https://www.swift.org/"))
        #expect(entry.title == "Swift")
        #expect(entry.visitCount == 7)
        #expect(entry.lastVisitedAt == Date(timeIntervalSinceReferenceDate: 750_000_000))
    }

    @Test func historyEntryNeedsAWebPage() throws {
        #expect(SafariData.historyEntry(url: "file:///tmp/a.html", title: nil, visitCount: 1, lastVisit: 0) == nil)
        #expect(SafariData.historyEntry(url: "not a url", title: nil, visitCount: 1, lastVisit: 0) == nil)
        let untitled = try #require(SafariData.historyEntry(url: "http://example.com/", title: nil, visitCount: 0, lastVisit: 0))
        #expect(untitled.title.isEmpty)
        #expect(untitled.visitCount == 1)
    }
}
