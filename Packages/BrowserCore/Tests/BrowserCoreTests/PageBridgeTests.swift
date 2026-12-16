import Foundation
import Testing
@testable import BrowserCore

/// What a hostile page can send to Koru's page-world bridges, posting to them directly.
@Suite struct PageBridgeTests {
    @Test func notificationsNeedASecureContext() {
        #expect(PageBridge.isSecureContext(scheme: "https", host: "example.com"))
        #expect(PageBridge.isSecureContext(scheme: "HTTPS", host: "example.com"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "localhost"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "app.localhost"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "127.0.0.1"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "127.1.2.3"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "[::1]"))
        #expect(PageBridge.isSecureContext(scheme: "http", host: "::1"))
        #expect(!PageBridge.isSecureContext(scheme: "http", host: "example.com"))
        #expect(!PageBridge.isSecureContext(scheme: "http", host: "127.0.0.1.evil.com"))
        #expect(!PageBridge.isSecureContext(scheme: "http", host: "localhost.evil.com"))
        #expect(!PageBridge.isSecureContext(scheme: "http", host: "127.0.0.999"))
        #expect(!PageBridge.isSecureContext(scheme: "http", host: "10.0.0.1"))
        #expect(!PageBridge.isSecureContext(scheme: "https", host: ""))
        #expect(!PageBridge.isSecureContext(scheme: "file", host: ""))
        #expect(!PageBridge.isSecureContext(scheme: "data", host: ""))
        #expect(!PageBridge.isSecureContext(scheme: "about", host: ""))
    }

    @Test func displayTextDropsInvisibleAndDirectionCharacters() {
        // "‮" would show "moc.knab" reversed, as if from another site.
        #expect(PageBridge.displayText("Your bank\u{202E}moc.evil", limit: 100) == "Your bankmoc.evil")
        #expect(PageBridge.displayText("a\u{200B}b\u{2066}c\u{200F}d\u{0}e\u{1B}[31m", limit: 100) == "abcde[31m")
        #expect(PageBridge.displayText("line one\nline two\r\nthree\u{2028}four", limit: 100) == "line one line two  three four")
        #expect(PageBridge.displayText("one\ntwo", limit: 100, keepsLineBreaks: true) == "one\ntwo")
        #expect(PageBridge.displayText("tab\there", limit: 100) == "tab here")
        #expect(PageBridge.displayText("👩‍💻 café 日本", limit: 100) == "👩‍💻 café 日本")
        #expect(PageBridge.displayText(String(repeating: "x", count: 5_000), limit: 200).count == 200)
        #expect(PageBridge.displayText("abc", limit: -1).isEmpty)
    }

    @Test func notificationIDsAreShortAndVisible() {
        #expect(PageBridge.isValidNotificationID("4F1C2D7E-0B6A-4B8E-9D47-1C0E2A3B4C5D"))
        #expect(!PageBridge.isValidNotificationID(""))
        #expect(!PageBridge.isValidNotificationID(String(repeating: "a", count: PageBridge.maxNotificationIDLength + 1)))
        #expect(!PageBridge.isValidNotificationID("id\nwith break"))
        #expect(!PageBridge.isValidNotificationID("id\u{202E}"))
    }

    @Test func oneSiteCantNameAnotherSitesNotification() {
        let gmailTagged = PageBridge.notificationIdentifier(site: "mail.example", tag: "inbox", id: "1")
        // evil.example picks the other site's identifier as its id, or as its tag.
        let byID = PageBridge.notificationIdentifier(site: "evil.example", tag: "", id: gmailTagged)
        let byTag = PageBridge.notificationIdentifier(site: "evil.example", tag: "mail.example inbox", id: "2")
        let byOldFormat = PageBridge.notificationIdentifier(site: "evil.example", tag: "", id: "mail.example inbox")
        #expect(Set([gmailTagged, byID, byTag, byOldFormat]).count == 4)
        #expect(!byID.hasPrefix("watch ") && !byTag.hasPrefix("watch "))
        #expect(byID.hasPrefix("page evil.example ") && byTag.hasPrefix("tag evil.example "))
        // A tag still replaces the same site's earlier notification with that tag.
        #expect(PageBridge.notificationIdentifier(site: "mail.example", tag: "inbox", id: "9") == gmailTagged)
    }

    @Test func consoleFloodIsCappedPerSecond() {
        var log = ConsoleLog()
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        for index in 0..<1_000 {
            log.record(ConsoleEntry(level: .log, message: "\(index)", time: start.addingTimeInterval(Double(index) / 10_000)))
        }
        #expect(log.entries.count == ConsoleLog.maxPerSecond)
        #expect(log.dropped == 1_000 - ConsoleLog.maxPerSecond)
        log.record(ConsoleEntry(level: .log, message: "later", time: start.addingTimeInterval(1.5)))
        #expect(log.entries.last?.message == "later")
    }

    @Test func consoleKeepsShortSources() {
        let entry = ConsoleEntry(level: .error, message: "x", source: String(repeating: "s", count: 1_000_000), line: 1)
        #expect(entry.source?.count == ConsoleLog.maxSourceLength)
    }
}
