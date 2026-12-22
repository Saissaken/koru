import Foundation
import Testing
@testable import BrowserCore

struct PageShareTests {
    @Test func sharesWebAddresses() throws {
        let url = try #require(URL(string: "https://example.com/a?b=1"))
        #expect(PageShare.shareableURL(url) == url)
        #expect(PageShare.shareableURL(URL(string: "HTTP://example.com")) != nil)
    }

    @Test func refusesPagesWithoutAWebAddress() {
        #expect(PageShare.shareableURL(nil) == nil)
        #expect(PageShare.shareableURL(URL(string: "about:blank")) == nil)
        #expect(PageShare.shareableURL(URL(string: "file:///Users/me/notes.html")) == nil)
        #expect(PageShare.shareableURL(URL(string: "koru://settings")) == nil)
        #expect(PageShare.shareableURL(URL(string: "https:///nohost")) == nil)
    }

    @Test func commandIsForPeopleOnly() throws {
        let share = try #require(CommandCatalog().descriptor(.pageShare))
        #expect(share.availableToAgents == false)
        #expect(share.arguments.isEmpty)
    }
}
