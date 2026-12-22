import Foundation
import Testing
@testable import BrowserCore

// Each test is an attack a hostile page or network tried, written as the input it would use.

@Suite struct AddressSpoofingTests {
    private func shown(_ text: String) throws -> String {
        AddressDisplay.text(for: try #require(URL(string: text)))
    }

    @Test func punycodeMatchesTheStandard() {
        #expect(Punycode.encode("\u{0430}pple") == "pple-43d") // Cyrillic a + "pple"
        #expect(Punycode.encode("b\u{00FC}cher") == "bcher-kva")
        #expect(Punycode.encode("\u{043F}\u{0440}\u{0438}\u{043C}\u{0435}\u{0440}") == "e1afmkfd")
        #expect(Punycode.encode(String(repeating: "\u{00E9}", count: 300)) == nil)
    }

    @Test func homographHostIsShownAsPunycode() {
        // "аpple.com" with a Cyrillic а must never read as apple.com.
        #expect(AddressDisplay.asciiHost("\u{0430}pple.com") == "xn--pple-43d.com")
        #expect(AddressDisplay.asciiHost("www.\u{0430}pple.com.") == "www.xn--pple-43d.com")
        #expect(AddressDisplay.asciiHost("Example.COM") == "example.com")
    }

    @Test func portStaysVisible() throws {
        // A page loading https://bank.com:8443/ is not bank.com.
        #expect(try shown("https://bank.com:8443/login") == "bank.com:8443")
        #expect(try shown("http://www.example.com:8080/") == "example.com:8080")
        #expect(try shown("https://www.bank.com:443/") == "bank.com")
        #expect(try shown("http://example.com:80/") == "example.com")
    }

    @Test func userInfoNeverShows() throws {
        #expect(try shown("https://accounts.google.com@evil.example/") == "evil.example")
        #expect(try shown("https://bank.com:secret@evil.example:444/") == "evil.example:444")
    }

    @Test func pageWrittenAddressesShowNoAuthorText() throws {
        // The text of a data: address is the attacker's own: "data:https://bank.com/login,..." shows only "data:".
        #expect(try shown("data:https://bank.com/login,%3Ch1%3ESign%20in") == "data:")
        #expect(try shown("javascript:alert(1)") == "javascript:")
        #expect(try shown("blob:https://evil.example/6f1d2c") == "evil.example")
        #expect(try shown("blob:null/6f1d2c") == "blob:")
        #expect(try shown("about:blank") == "about:blank")
    }

    @Test func wwwOnlyComesOffARealDomain() throws {
        #expect(try shown("https://www.com/") == "www.com")
        #expect(try shown("http://[::1]:8080/") == "[::1]:8080")
    }

    @Test func blankAndDataPagesAreNotCalledLocal() throws {
        // UI-4: an opener writing into about:blank must not get "doesn't come from the internet".
        for text in ["about:blank", "data:text/html,hi", "blob:https://evil.example/1"] {
            let url = try #require(URL(string: text))
            #expect(ConnectionSecurity.evaluate(url: url, hasOnlySecureContent: true, certificateProblem: nil) == .writtenByPage)
        }
    }
}

@Suite struct PermissionSchemeTests {
    @Test func plainHTTPPagesCantUseHTTPSGrants() {
        // PERM-1: a café attacker rewriting http://bank.com must not reach https://bank.com's notifications.
        #expect(SitePermissionStore.requestingSite(host: "bank.com", port: 0, scheme: "http") == nil)
        #expect(SitePermissionStore.requestingSite(host: "bank.com", port: 0, scheme: "https") == "bank.com")
        #expect(SitePermissionStore.requestingSite(host: "localhost", port: 3000, scheme: "http") == "localhost:3000")
        #expect(SitePermissionStore.requestingSite(host: "", port: 0, scheme: "file") == nil)
        #expect(SitePermissionStore.requestingSite(host: "evil.example", port: 0, scheme: "data") == nil)
    }
}

@Suite struct DownloadNameTrickTests {
    @Test func rightToLeftOverrideIsRemoved() {
        // "photo\u{202E}gpj.app" draws as "photoppa.jpg".
        let name = DownloadNaming.sanitized("photo\u{202E}gpj.app")
        #expect(!name.unicodeScalars.contains { $0.value == 0x202E })
        #expect(name.hasSuffix(".app"))
        #expect(!DownloadNaming.sanitized("a\u{200B}b\u{2066}c.txt").unicodeScalars.contains { $0.value == 0x200B || $0.value == 0x2066 })
    }

    @Test func paddingCantHideTheExtension() {
        let padded = "invoice.pdf" + String(repeating: " ", count: 60) + ".command"
        #expect(DownloadNaming.sanitized(padded) == "invoice_pdf.command")
        #expect(DownloadNaming.sanitized("report\u{2800}\u{2800}\u{3164}.txt") == "report .txt")
    }

    @Test func doubleExtensionIsDefused() {
        // Finder hides ".command" by default and would show "invoice.pdf".
        #expect(DownloadNaming.sanitized("invoice.pdf.command") == "invoice_pdf.command")
        #expect(DownloadNaming.sanitized("Holiday.JPG.app") == "Holiday_JPG.app")
        #expect(DownloadNaming.sanitized("link.html.webloc") == "link_html.webloc")
        // Real names stay as they are.
        #expect(DownloadNaming.sanitized("Koru 1.2.dmg") == "Koru 1.2.dmg")
        #expect(DownloadNaming.sanitized("archive.tar.gz") == "archive.tar.gz")
        #expect(DownloadNaming.sanitized("photo.jpg") == "photo.jpg")
        #expect(DownloadNaming.sanitized(".pdf.command") == "pdf.command")
    }

    @Test func trailingDotsAndTraversal() {
        #expect(DownloadNaming.sanitized("..") == "Download")
        #expect(DownloadNaming.sanitized("setup.command. . .") == "setup.command")
        #expect(DownloadNaming.sanitized("../../Library/LaunchAgents/x.plist") == "-..-Library-LaunchAgents-x.plist")
    }

    @Test func riskyTypes() {
        for name in ["a.app", "a.command", "a.terminal", "a.webloc", "a.inetloc", "a.fileloc", "a.pkg", "A.TOOL"] {
            #expect(DownloadNaming.isRisky(name))
        }
        #expect(!DownloadNaming.isRisky("a.pdf"))
        #expect(!DownloadNaming.isRisky("command"))
    }
}

@Suite struct FaviconFormatTests {
    @Test func iconFormatsPass() {
        #expect(FaviconFormat.isAllowed(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0])))
        #expect(FaviconFormat.isAllowed(Data([0x00, 0x00, 0x01, 0x00, 0x01, 0x00])))
        #expect(FaviconFormat.isAllowed(Data("GIF89a....".utf8)))
        #expect(FaviconFormat.isAllowed(Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0])))
        #expect(FaviconFormat.isAllowed(Data("RIFF\u{0}\u{0}\u{0}\u{0}WEBPVP8 ".utf8)))
        #expect(FaviconFormat.isAllowed(Data("\u{FEFF}  <?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)))
    }

    @Test func otherImageParsersNeverRun() {
        // A "favicon.ico" that is really a PDF, a TIFF or a PSD would reach ImageIO outside the sandbox.
        #expect(!FaviconFormat.isAllowed(Data("%PDF-1.7\n".utf8)))
        #expect(!FaviconFormat.isAllowed(Data([0x49, 0x49, 0x2A, 0x00, 0, 0, 0, 0])))
        #expect(!FaviconFormat.isAllowed(Data([0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 0])))
        #expect(!FaviconFormat.isAllowed(Data("8BPS\u{0}\u{1}".utf8)))
        #expect(!FaviconFormat.isAllowed(Data("<html><body>not found</body></html>".utf8)))
        #expect(!FaviconFormat.isAllowed(Data()))
        var huge = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        huge.append(Data(count: FaviconFormat.maxBytes))
        #expect(!FaviconFormat.isAllowed(huge))
    }
}

@Suite struct PageInterruptionTests {
    @Test func backgroundTabsNeverShowDialogs() {
        // UI-3: `for(;;) alert()` in a background tab used to put an app-modal alert over everything.
        // Now it waits for you to open the tab, and only then counts.
        var page = PageInterruptions()
        let outcome1 = page.dialog(isOnScreen: false)
        #expect(outcome1 == .waitUntilShown)
        let outcome2 = page.dialog(isOnScreen: true)
        #expect(outcome2 == .show(offersToBlock: false))
        let outcome3 = page.dialog(isOnScreen: true)
        #expect(outcome3 == .show(offersToBlock: true))
        page.blockDialogs()
        for _ in 0..<100 { let outcome = page.dialog(isOnScreen: true); #expect(outcome == .refuse) }
        let blockedInBackground = page.dialog(isOnScreen: false)
        #expect(blockedInBackground == .refuse)
    }

    @Test func reloadingDoesntUnblock() {
        var page = PageInterruptions()
        page.pageDidCommit(host: "evil.example", startedByKoru: true)
        page.blockDialogs()
        page.pageDidCommit(host: "www.evil.example", startedByKoru: false) // location.reload() or a link on the site
        let outcome5 = page.dialog(isOnScreen: true)
        #expect(outcome5 == .refuse)
        page.pageDidCommit(host: "news.example", startedByKoru: false)
        let outcome6 = page.dialog(isOnScreen: true)
        #expect(outcome6 == .show(offersToBlock: false))
        page.blockDialogs()
        page.pageDidCommit(host: "news.example", startedByKoru: true) // the person typed the address again
        let outcome7 = page.dialog(isOnScreen: true)
        #expect(outcome7 == .show(offersToBlock: false))
    }

    @Test func aPageCantDropHundredsOfFiles() {
        // DL-2: `for (i of range) a.click()` on <a download>.
        var page = PageInterruptions()
        let outcome8 = page.download(isOnScreen: true)
        #expect(outcome8 == .allow)
        let outcome9 = page.download(isOnScreen: true)
        #expect(outcome9 == .ask)
        page.answerSeveralDownloads(false)
        for _ in 0..<500 { let outcome = page.download(isOnScreen: true); #expect(outcome == .refuse) }
    }

    @Test func severalDownloadsOnceAllowed() {
        var page = PageInterruptions()
        let outcome11 = page.download(isOnScreen: false)
        #expect(outcome11 == .allow)
        let outcome12 = page.download(isOnScreen: false)
        #expect(outcome12 == .refuse)
        let outcome13 = page.download(isOnScreen: true)
        #expect(outcome13 == .ask)
        page.answerSeveralDownloads(true)
        let outcome14 = page.download(isOnScreen: true)
        #expect(outcome14 == .allow)
        page.pageDidCommit(host: "other.example", startedByKoru: false)
        let outcome15 = page.download(isOnScreen: true)
        #expect(outcome15 == .allow)
        let outcome16 = page.download(isOnScreen: true)
        #expect(outcome16 == .ask)
    }
}
