import Foundation
import Testing
@testable import BrowserCore

@Suite struct LinkTabOrderTests {
    let t0 = Date(timeIntervalSince1970: 0)

    @Test func linksFromOnePageKeepTheirOrder() {
        var list = TabList()
        let page = list.open(Tab())
        let other = list.open(Tab())
        list.select(page)
        let one = list.open(Tab(), openedBy: page, selecting: false)
        let two = list.open(Tab(), openedBy: page, selecting: false)
        let three = list.open(Tab(), openedBy: page, selecting: false)
        #expect(list.tabs.map(\.id) == [page, one, two, three, other])
        #expect(list.tab(two)?.openerID == page)
        #expect(list.selectedID == page)
    }

    @Test func closingALinkTabGoesBackToItsOpener() {
        var list = TabList()
        let page = list.open(Tab(), at: t0)
        let recent = list.open(Tab(), at: t0.addingTimeInterval(1))
        list.select(page, at: t0.addingTimeInterval(2))
        let child = list.open(Tab(), openedBy: page, at: t0.addingTimeInterval(3))
        list.select(recent, at: t0.addingTimeInterval(4))
        list.select(child, at: t0.addingTimeInterval(5))
        // Another tab was used in between: the most recently used one wins.
        list.close(child, at: t0.addingTimeInterval(6))
        #expect(list.selectedID == recent)

        list.select(page, at: t0.addingTimeInterval(7))
        let next = list.open(Tab(), openedBy: page, at: t0.addingTimeInterval(8))
        list.select(recent, at: t0.addingTimeInterval(9))
        list.select(next, at: t0.addingTimeInterval(10))
        list.close(next, at: t0.addingTimeInterval(11))
        #expect(list.selectedID == recent)
    }

    @Test func closingStraightAwayReturnsToOpener() {
        var list = TabList()
        let page = list.open(Tab(), at: t0)
        let recent = list.open(Tab(), at: t0.addingTimeInterval(1))
        list.select(page, at: t0.addingTimeInterval(2))
        let child = list.open(Tab(), openedBy: page, at: t0.addingTimeInterval(3))
        list.select(recent, at: t0.addingTimeInterval(4))
        list.select(page, at: t0.addingTimeInterval(5))
        let other = list.open(Tab(), openedBy: page, at: t0.addingTimeInterval(6))
        #expect(list.tabs.map(\.id) == [page, child, other, recent])
        list.close(other, at: t0.addingTimeInterval(7))
        #expect(list.selectedID == page)
    }

    @Test func returnTargetIsNotSaved() throws {
        var list = TabList()
        let page = list.open(Tab())
        list.open(Tab(), openedBy: page)
        let data = try JSONEncoder().encode(list)
        let decoded = try JSONDecoder().decode(TabList.self, from: data)
        #expect(decoded.tabs == list.tabs)
        #expect(decoded.selectedID == list.selectedID)
    }

    @Test func oldSessionsWithoutOpenerStillLoad() throws {
        let json = #"{"tabs":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"A","lastActiveAt":0}]}"#
        let list = try JSONDecoder().decode(TabList.self, from: Data(json.utf8))
        #expect(list.tabs.first?.openerID == nil)
    }
}

@Suite struct ReopenClosedTabTests {
    @Test func reopenedTabGoesBackToItsPlace() throws {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        let c = list.open(Tab())
        let remembered = list.closeRemembering(b)
        let closed = try #require(remembered)
        #expect(closed.previousID == a)
        list.restore(closed)
        #expect(list.tabs.map(\.id) == [a, b, c])
        #expect(list.selectedID == b)
    }

    @Test func fallsBackToTheOldPositionWhenTheNeighbourIsGone() throws {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        let c = list.open(Tab())
        let d = list.open(Tab())
        let remembered = list.closeRemembering(c)
        let closed = try #require(remembered)
        list.close(b)
        list.restore(closed)
        #expect(list.tabs.map(\.id) == [a, d, c])
    }

    @Test func firstTabGoesBackFirst() throws {
        var list = TabList()
        let a = list.open(Tab())
        let b = list.open(Tab())
        let remembered = list.closeRemembering(a)
        let closed = try #require(remembered)
        list.restore(closed)
        #expect(list.tabs.map(\.id) == [a, b])
    }
}

@Suite struct PastedAddressTests {
    @Test(arguments: [
        ("<https://example.com/a>", "https://example.com/a"),
        ("\u{201C}https://example.com/a\u{201D}", "https://example.com/a"),
        ("\"apple.com\"", "https://apple.com"),
        ("'apple.com'", "https://apple.com"),
        ("https://example.com/a/very/long/\n  path?x=1", "https://example.com/a/very/long/path?x=1"),
        ("  <https://example.com/one\r\n/two>  ", "https://example.com/one/two"),
    ])
    func pastedAddressesOpen(input: String, expected: String) {
        #expect(AddressInput.resolve(input) == .url(URL(string: expected)!))
    }

    @Test(arguments: ["\"exact phrase\"", "\u{201C}koru browser\u{201D}", "first line\nsecond line", "javascript:alert(1)"])
    func otherTextStaysASearch(input: String) {
        #expect(AddressInput.resolve(input) == .search(input))
    }

    @Test func completesASingleWordToADomain() {
        #expect(AddressInput.completedDomain(" Apple ") == URL(string: "https://www.apple.com"))
        #expect(AddressInput.completedDomain("my-site2") == URL(string: "https://www.my-site2.com"))
        #expect(AddressInput.completedDomain("two words") == nil)
        #expect(AddressInput.completedDomain("apple.com") == nil)
        #expect(AddressInput.completedDomain("-x") == nil)
        #expect(AddressInput.completedDomain("") == nil)
    }
}

@Suite struct CommandBarDraftTests {
    let t0 = Date(timeIntervalSince1970: 1000)

    @Test func comesBackWithinAMinute() {
        var draft = CommandBarDraft()
        draft.keep("swift test", at: t0)
        #expect(draft.text(at: t0.addingTimeInterval(30)) == "swift test")
        #expect(draft.text(at: t0.addingTimeInterval(61)) == nil)
    }

    @Test func blankTextOrClearForgets() {
        var draft = CommandBarDraft()
        draft.keep("abc", at: t0)
        draft.keep("   ", at: t0)
        #expect(draft.text(at: t0) == nil)
        draft.keep("abc", at: t0)
        draft.clear()
        #expect(draft.text(at: t0) == nil)
    }
}

@Suite struct DownloadFinderTouchesTests {
    @Test func combinedProgressAddsUpRunningDownloads() {
        var list = DownloadList()
        #expect(list.combinedProgress == nil)
        let a = Download(fileName: "a", receivedBytes: 50, totalBytes: 100)
        let b = Download(fileName: "b", receivedBytes: 0, totalBytes: 300)
        let unknown = Download(fileName: "c", receivedBytes: 999)
        list.add(a)
        list.add(unknown)
        #expect(list.combinedProgress == 0.5)
        list.add(b)
        #expect(list.combinedProgress == 50.0 / 400.0)
        list.finish(a.id)
        list.finish(b.id)
        list.finish(unknown.id)
        #expect(list.combinedProgress == nil)
    }

    @Test func unknownSizesOnlyShowAnEmptyBar() {
        var list = DownloadList()
        list.add(Download(fileName: "c", receivedBytes: 10))
        #expect(list.combinedProgress == 0)
    }

    @Test func whereFromDropsCredentialsAndOtherSchemes() {
        let signed = Download(fileName: "a", sourceURL: URL(string: "https://user:secret@example.com/f.zip?x=1"))
        #expect(signed.whereFrom == "https://example.com/f.zip?x=1")
        #expect(Download(fileName: "b", sourceURL: URL(string: "blob:https://example.com/123")).whereFrom == nil)
        #expect(Download(fileName: "c").whereFrom == nil)
    }
}

@Suite struct LinkClipboardTests {
    @Test func titledLinkIsEscaped() throws {
        let url = try #require(URL(string: "https://example.com/a?b=1&c=2"))
        let link = LinkClipboard(url: url, title: "  Tom & Jerry <\"best\"> ")
        #expect(link.plainText == "https://example.com/a?b=1&c=2")
        #expect(link.html == #"<a href="https://example.com/a?b=1&amp;c=2">Tom &amp; Jerry &lt;&quot;best&quot;&gt;</a>"#)
    }

    @Test func untitledPageUsesTheHost() throws {
        let link = LinkClipboard(url: try #require(URL(string: "https://example.com/x")), title: " ")
        #expect(link.title == "example.com")
    }
}
