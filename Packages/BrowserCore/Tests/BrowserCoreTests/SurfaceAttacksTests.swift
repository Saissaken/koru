import Foundation
import Testing
@testable import BrowserCore

/// Exploit attempts from the 2026-12-21 attack run on the features merged that week
/// (docs/audits/security/2026-12-21-surface2.md). Each stays as a regression test.
@Suite struct SurfaceAttacksTests {
    private static func completion(_ addresses: [String]) -> AddressCompletion {
        AddressCompletion(history: addresses.map {
            HistoryEntry(url: URL(string: $0)!, title: "", lastVisitedAt: Date(timeIntervalSince1970: 0), visitCount: 1)
        })
    }

    /// NAV3-1: one visit to a look-alike host (a redirect, a popup) was enough for ⌘T to turn the
    /// whole address the person typed into it: "github.com" then Return opened the attacker's site.
    @Test(arguments: ["https://github.com.attacker.example/", "https://github.com-login.example/", "https://github.company/",
                      "https://github.com.ar.attacker.example/"])
    func typedHostNeverBecomesALookAlike(_ lookAlike: String) {
        #expect(Self.completion([lookAlike]).completion(for: "github.com") == nil)
        #expect(Self.completion([lookAlike]).completion(for: "https://www.github.com") == nil)
        #expect(Self.completion(["https://github.com/", lookAlike]).completion(for: "github.com") == nil)
    }

    @Test func completionStillFillsInPortsCountriesAndPartialNames() {
        #expect(Self.completion(["https://google.com.ar/"]).completion(for: "google.com") == "google.com.ar")
        #expect(Self.completion(["https://bbc.co.uk/"]).completion(for: "bbc.co") == "bbc.co.uk")
        #expect(Self.completion(["http://localhost:3000/"]).completion(for: "localhost") == "localhost:3000")
        #expect(Self.completion(["https://example.com:8443/"]).completion(for: "example.com") == "example.com:8443")
        #expect(Self.completion(["https://github.com/"]).completion(for: "github.co") == "github.com")
        #expect(Self.completion(["https://en.wikipedia.org/"]).completion(for: "en.wi") == "en.wikipedia.org")
    }

    @Test func wholeIPAddressGetsNoMoreDigits() {
        #expect(Self.completion(["http://192.168.0.10/"]).completion(for: "192.168.0.1") == nil)
        #expect(Self.completion(["http://192.168.0.10/"]).completion(for: "192.168.0") == "192.168.0.10")
    }

    /// IMP2-1: `profiles.ini` names each profile's folder; one another app wrote could point the
    /// import at any folder ("../..", an absolute path) and Koru read its databases.
    @Test func firefoxProfilesOutsideTheDataFolderAreSkipped() {
        let ini = """
        [Profile0]
        Name=Escape
        IsRelative=1
        Path=../../Library/Containers

        [Profile1]
        Name=Absolute
        IsRelative=1
        Path=/etc

        [Profile2]
        Name=Sneaky
        IsRelative=1
        Path=Profiles/../../x

        [Profile3]
        Name=Work
        IsRelative=1
        Path=Profiles/abc.work
        """
        #expect(FirefoxData.profiles(ini: ini, browserName: "Firefox").map(\.folder) == ["Profiles/abc.work"])
    }

    /// IMP2-2: a chain of thousands of folders each inside the next made every bookmark walk the
    /// whole chain (quadratic) and came out deeper than any real tree.
    @Test func deepFolderChainsStayBounded() throws {
        var rows = (0..<5000).map { FirefoxData.BookmarkRow(id: Int64($0 + 2), parent: Int64($0 + 1), title: "f", url: nil) }
        rows.append(FirefoxData.BookmarkRow(id: 9999, parent: 5001, title: "deep", url: "https://example.com/"))
        rows.append(FirefoxData.BookmarkRow(id: 10000, parent: 3, title: "shallow", url: "https://example.org/"))
        let pages = FirefoxData.bookmarks(rows)
        #expect(pages.map(\.url.host) == ["example.org"])

        var items: [[String: Any]] = (0..<5000).map { ["id": String($0), "parentId": String($0 + 1), "title": "f"] }
        items.append(["id": "leaf", "parentId": "0", "title": "deep", "url": "https://example.com/"])
        items.append(["id": "top", "title": "top", "url": "https://example.org/"])
        let plist = try PropertyListSerialization.data(fromPropertyList: items, format: .xml, options: 0)
        #expect(try OrionData.bookmarks(plist: plist).map(\.url.host) == ["example.org"])
    }

    /// NAV3-2: a network attacker who blocks port 443 of a site that must use HTTPS (HSTS) got
    /// Koru to offer plain HTTP for it, and Continue kept that site on HTTP until Koru quit.
    @Test func sitesThatMustUseHTTPSNeverOfferHTTP() {
        let url = URL(string: "http://paypal.com/")
        #expect(!PageFailure.httpsUnavailable.actions(for: url, canGoBack: false, hasCertificate: false, requiresHTTPS: true)
            .contains(.continueOverHTTP))
        #expect(PageFailure.httpsUnavailable.actions(for: URL(string: "http://example.com/"), canGoBack: false, hasCertificate: false)
            .contains(.continueOverHTTP))
        #expect(CertificateExceptions().requiresHTTPS("paypal.com"))
    }
}
