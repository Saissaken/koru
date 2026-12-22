@testable import AdBlockRules
@testable import BrowserCore
import Foundation
import Testing

@Suite struct BlockedRequestMatcherTests {
    func matcher(_ text: String) -> BlockedRequestMatcher {
        BlockedRequestMatcher([FilterListConverter.convert(text)])
    }

    @Test func keepsOnlyPlainHostFilters() {
        let m = matcher("||ads.example.com^\n||t.net^$third-party\n||x.com/banner^\n||s.com^$script\n||d.com^$domain=a.com\n/ads/*\n||p.org")
        #expect(m.hosts == ["ads.example.com", "p.org"])
        #expect(m.thirdPartyHosts == ["t.net"])
        #expect(!m.isEmpty)
        #expect(BlockedRequestMatcher().isEmpty)
    }

    @Test func countsBlockedHostsAndSubdomains() {
        let m = matcher("||ads.example.com^\n||doubleclick.net^")
        let urls = [
            "https://ads.example.com/a.js",
            "https://cdn.ads.example.com/b.png",
            "https://securepubads.g.doubleclick.net/tag",
            "https://example.com/ok.js",
            "https://notdoubleclick.net/x",
            "data:image/png;base64,AAAA",
            "not a url",
        ]
        #expect(m.blockedCount(of: urls, onPage: "news.site.com") == 3)
    }

    @Test func thirdPartyOnlyBlocksOtherSites() {
        let m = matcher("||tracker.com^$third-party")
        #expect(m.blockedCount(of: ["https://tracker.com/p"], onPage: "news.com") == 1)
        #expect(m.blockedCount(of: ["https://cdn.tracker.com/p"], onPage: "www.tracker.com") == 0)
        #expect(m.blockedCount(of: ["https://tracker.com/p"], onPage: "") == 1)
        let uk = matcher("||tracker.co.uk^$third-party")
        #expect(uk.blockedCount(of: ["https://tracker.co.uk/p"], onPage: "a.co.uk") == 1)
        #expect(uk.blockedCount(of: ["https://cdn.tracker.co.uk/p"], onPage: "www.tracker.co.uk") == 0)
    }

    @Test func exceptionsLetRequestsThrough() {
        let m = matcher("||ads.com^\n@@||good.ads.com^\n@@||site.com^$document")
        #expect(m.blockedCount(of: ["https://ads.com/", "https://good.ads.com/", "https://x.good.ads.com/"], onPage: "a.com") == 1)
        #expect(m.blockedCount(of: ["https://ads.com/"], onPage: "www.site.com") == 0)
        #expect(m.allowedPageSites == ["site.com"])
    }

    @Test func hostFromFilter() {
        let anchor = FilterListConverter.domainAnchor
        #expect(BlockedRequestMatcher.host(fromFilter: anchor + #"a\.b\.com[/:]"#) == "a.b.com")
        #expect(BlockedRequestMatcher.host(fromFilter: anchor + #"a\.com"#) == "a.com")
        #expect(BlockedRequestMatcher.host(fromFilter: anchor + #"a\.com/x"#) == nil)
        #expect(BlockedRequestMatcher.host(fromFilter: #"^https://a\.com"#) == nil)
    }

    @Test func roundTripsThroughJSON() throws {
        let m = matcher("||ads.com^\n||t.net^$third-party\n@@||ok.ads.com^")
        let data = try JSONEncoder().encode(m)
        #expect(try JSONDecoder().decode(BlockedRequestMatcher.self, from: data) == m)
    }
}
