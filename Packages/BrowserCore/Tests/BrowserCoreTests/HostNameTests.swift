@testable import BrowserCore
import Foundation
import Testing

struct HostNameTests {
    @Test func dropsOnlyALeadingWWW() {
        #expect(HostName.withoutWWW("www.example.com") == "example.com")
        #expect(HostName.withoutWWW("WWW.Example.com") == "Example.com")
        #expect(HostName.withoutWWW("example.com") == "example.com")
        #expect(HostName.withoutWWW("mail.www.example.com") == "mail.www.example.com")
        #expect(HostName.withoutWWW("awww.example.com") == "awww.example.com")
    }

    @Test func neverLeavesABareTopLevelName() {
        #expect(HostName.withoutWWW("www.com") == "www.com")
        #expect(HostName.withoutWWW("www.") == "www.")
        #expect(HostName.withoutWWW("").isEmpty)
    }

    @Test func commandBarFindsHostsWithWWWInTheMiddle() {
        let entry = FoldedText(title: "Mail", url: URL(string: "https://mail.www.example.com/inbox"))
        #expect(entry.host == "mail.www.example.com")
    }
}
