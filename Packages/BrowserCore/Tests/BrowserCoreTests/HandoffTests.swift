import Foundation
import Testing
@testable import BrowserCore

@Suite struct HandoffTests {
    private let page = URL(string: "https://example.com/news?id=7#top")!

    @Test func offersTheCurrentWebPage() {
        let offered = Handoff.page(url: page, title: "  News  ", isPrivate: false, isEnabled: true)
        #expect(offered == Handoff.Page(url: page, title: "News"))
    }

    @Test func neverOffersAPrivatePage() {
        #expect(Handoff.page(url: page, title: "News", isPrivate: true, isEnabled: true) == nil)
    }

    @Test func offersNothingWhenTurnedOff() {
        #expect(Handoff.page(url: page, title: "News", isPrivate: false, isEnabled: false) == nil)
    }

    @Test func offersNothingWithoutAPage() {
        #expect(Handoff.page(url: nil, title: "", isPrivate: false, isEnabled: true) == nil)
    }

    @Test(arguments: ["about:blank", "file:///Users/me/notes.html", "koru://settings", "data:text/html,hi", "http:///path"])
    func keepsPagesOtherDevicesCantOpen(_ address: String) {
        #expect(Handoff.page(url: URL(string: address), title: "Page", isPrivate: false, isEnabled: true) == nil)
    }

    @Test func dropsTheUserNameAndPassword() {
        let offered = Handoff.page(url: URL(string: "https://me:secret@example.com/a")!, title: "A", isPrivate: false, isEnabled: true)
        #expect(offered?.url.absoluteString == "https://example.com/a")
    }

    @Test func fallsBackToTheHostForAnUntitledPage() {
        #expect(Handoff.page(url: page, title: " ", isPrivate: false, isEnabled: true)?.title == "example.com")
    }

    @Test func settingIsOnByDefaultAndKeptWhenMissing() throws {
        #expect(BrowserSettings().handsOffPages)
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(decoded.handsOffPages)
        var off = BrowserSettings()
        off.handsOffPages = false
        let roundTrip = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(off))
        #expect(!roundTrip.handsOffPages)
    }
}
