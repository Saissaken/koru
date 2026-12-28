import Foundation
import Testing
@testable import BrowserCore

private let storeID = "ddkjiahejlhfcafbddmgiahcphecmpfh"
private let otherID = "eimadpbcbfnmbkopoojfekhnkhdbieeh"

private func installed(_ id: String, version: String, permissions: [String] = ["storage"], hosts: [String] = ["https://a.com/*"]) throws -> InstalledExtension {
    let json = """
    {"name": "Test", "version": "\(version)", "manifest_version": 3,
     "permissions": \(permissions.debugDescription), "host_permissions": \(hosts.debugDescription)}
    """
    return InstalledExtension(id: id, manifest: try ExtensionManifest(json: Data(json.utf8)), source: .webStore(id))
}

@Suite struct ExtensionVersionTests {
    @Test func comparesPartByPart() throws {
        let older = try #require(ExtensionVersion("1.9.2"))
        let newer = try #require(ExtensionVersion("1.10"))
        #expect(older < newer)
        #expect(try #require(ExtensionVersion("2025.1203.1")) > newer)
    }

    @Test func missingPartsCountAsZero() throws {
        #expect(try #require(ExtensionVersion("1.2")) == ExtensionVersion("1.2.0.0"))
        #expect(try #require(ExtensionVersion("1.2")) < ExtensionVersion("1.2.0.1")!)
    }

    @Test func refusesWhatChromeRefuses() {
        #expect(ExtensionVersion("") == nil)
        #expect(ExtensionVersion("1..2") == nil)
        #expect(ExtensionVersion("1.2.3.4.5") == nil)
        #expect(ExtensionVersion("1.2b") == nil)
        #expect(ExtensionVersion("70000") == nil)
        #expect(ExtensionVersion("-1") == nil)
    }
}

@Suite struct ExtensionUpdateCheckTests {
    @Test func asksForEveryExtensionInOneRequest() throws {
        let url = try #require(ChromeWebStore.updateCheckURL(
            for: [(id: storeID, version: "1.2"), (id: otherID, version: "4.9.3")], chromeVersion: "146.0.0.0"))
        #expect(url.host == "clients2.google.com")
        #expect(url.path == "/service/update2/crx")
        let query = try #require(url.query)
        #expect(query.contains("prodversion=146.0.0.0"))
        #expect(query.contains("x=id%3D\(storeID)%26v%3D1.2%26uc"))
        #expect(query.contains("x=id%3D\(otherID)%26v%3D4.9.3%26uc"))
        #expect(!query.contains("response=redirect"))
    }

    @Test func leavesOutWhatCanNotBeAsked() {
        #expect(ChromeWebStore.updateCheckURL(for: [], chromeVersion: "146.0.0.0") == nil)
        #expect(ChromeWebStore.updateCheckURL(for: [(id: "not-an-id", version: "1")], chromeVersion: "146.0.0.0") == nil)
        #expect(ChromeWebStore.updateCheckURL(for: [(id: storeID, version: "1&x=2")], chromeVersion: "146.0.0.0") == nil)
    }

    @Test func claimsTheChromeVersionOfTheUserAgent() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ChromeWebStore.chromeVersion(on: date) == "\(UserAgent.chromeMajor(on: date)).0.0.0")
    }

    @Test func readsOfferedVersions() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0" server="prod">
          <daystart elapsed_days="7000" elapsed_seconds="100"/>
          <app appid="\(storeID)" cohort="1::" status="ok">
            <updatecheck codebase="https://clients2.googleusercontent.com/crx/blobs/x.crx" status="ok" version="2025.1203.1"/>
          </app>
          <app appid="\(otherID)" status="ok"><updatecheck status="noupdate"/></app>
          <app appid="aapbdbdomjkkjkaonfhkkikfgjllcleb" status="error-unknownApplication"/>
        </gupdate>
        """
        let offered = ChromeWebStore.offeredVersions(in: Data(xml.utf8))
        #expect(offered == [storeID: ExtensionVersion("2025.1203.1")!])
        #expect(ChromeWebStore.offeredVersions(in: Data("not xml".utf8)).isEmpty)
    }

    @Test func updatesOnlyOlderVersions() throws {
        let list = [try installed(storeID, version: "2025.1.1"), try installed(otherID, version: "5.0")]
        let offered = [storeID: ExtensionVersion("2025.1203.1")!, otherID: ExtensionVersion("4.9")!]
        #expect(ChromeWebStore.updates(for: list, offered: offered) == [storeID])
        #expect(ChromeWebStore.updates(for: list, offered: [:]).isEmpty)
    }

    @Test func noticesAnUpdateThatAsksForMore() throws {
        let old = try installed(storeID, version: "1")
        let same = try installed(storeID, version: "2")
        let less = try installed(storeID, version: "2", permissions: [])
        let morePermissions = try installed(storeID, version: "2", permissions: ["storage", "history"])
        let moreSites = try installed(storeID, version: "2", hosts: ["<all_urls>"])
        #expect(!same.asksForMore(than: old))
        #expect(!less.asksForMore(than: old))
        #expect(morePermissions.asksForMore(than: old))
        #expect(moreSites.asksForMore(than: old))
    }

    /// EXT2-4: the update service offers 3.0, and the download is an older signed 1.0 (a stale
    /// mirror, or a version with a known hole): it must not replace 2.0.
    @Test func anUpdateNeverGoesBack() throws {
        let current = try installed(storeID, version: "2.0")
        #expect(try installed(storeID, version: "1.9.9").isOlder(than: current))
        #expect(try !installed(storeID, version: "2").isOlder(than: current))
        #expect(try !installed(storeID, version: "2.0.1").isOlder(than: current))
    }

    @Test func checksOnceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var preferences = ExtensionPreferences()
        #expect(preferences.updateCheckIsDue(at: now))
        preferences.lastUpdateCheck = now
        #expect(!preferences.updateCheckIsDue(at: now.addingTimeInterval(60 * 60)))
        #expect(preferences.updateCheckIsDue(at: now.addingTimeInterval(ChromeWebStore.updateInterval)))
        #expect(preferences.updateCheckIsDue(at: now.addingTimeInterval(-60)))
    }

    @Test func remembersTheLastCheck() throws {
        var preferences = ExtensionPreferences()
        preferences.lastUpdateCheck = Date(timeIntervalSince1970: 1_800_000_000)
        let decoded = try JSONDecoder().decode(ExtensionPreferences.self, from: JSONEncoder().encode(preferences))
        #expect(decoded.lastUpdateCheck == preferences.lastUpdateCheck)
        let old = try JSONDecoder().decode(ExtensionPreferences.self, from: Data(#"{"developerMode": true}"#.utf8))
        #expect(old.lastUpdateCheck == nil)
    }
}
