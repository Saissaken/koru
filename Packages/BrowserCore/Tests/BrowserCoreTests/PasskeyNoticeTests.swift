import Foundation
import Testing
@testable import BrowserCore

struct PasskeyNoticeTests {
    @Test func staysQuietPerSiteAfterANotice() {
        var notice = PasskeyNotice()
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(notice.mayShow(for: "github.com", now: start))
        notice.shown(for: "github.com", now: start)
        #expect(!notice.mayShow(for: "github.com", now: start.addingTimeInterval(30)))
        #expect(notice.mayShow(for: "google.com", now: start.addingTimeInterval(30)))
        #expect(notice.mayShow(for: "github.com", now: start.addingTimeInterval(PasskeyNotice.quietPeriod)))
    }

    @Test func aNoticeNotShownKeepsTheSiteAllowed() {
        let notice = PasskeyNotice()
        #expect(notice.mayShow(for: "github.com"))
        #expect(notice.mayShow(for: "github.com"))
    }
}
