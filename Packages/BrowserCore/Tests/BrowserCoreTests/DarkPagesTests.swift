import Foundation
import Testing
@testable import BrowserCore

@Suite struct DarkPagesTests {
    @Test func storesTypedSitesNormalized() {
        var settings = DarkPagesSettings()
        #expect(settings.setMode(.dark, for: "https://www.Example.com/path") == "example.com")
        #expect(settings.setMode(.dark, for: "about:blank") == nil)
        #expect(settings.sites == ["example.com": .dark])
        settings.setMode(nil, for: "example.com")
        #expect(settings.sites.isEmpty)
    }

    @Test func mostSpecificSiteWins() {
        var settings = DarkPagesSettings()
        settings.setMode(.dark, for: "google.com")
        settings.setMode(.light, for: "docs.google.com")
        #expect(settings.mode(forHost: "www.google.com") == .dark)
        #expect(settings.mode(forHost: "mail.google.com") == .dark)
        #expect(settings.mode(forHost: "docs.google.com") == .light)
        #expect(settings.mode(forHost: "a.docs.google.com") == .light)
        #expect(settings.mode(forHost: "notgoogle.com") == nil)
    }

    @Test func siteChoiceBeatsTheAutomaticSetting() {
        var settings = DarkPagesSettings(autoDarken: true)
        // Automatic: only light pages, only while the Mac is dark.
        #expect(settings.isDark(host: "a.com", macIsDark: true, pageIsLight: true))
        #expect(!settings.isDark(host: "a.com", macIsDark: true, pageIsLight: false))
        #expect(!settings.isDark(host: "a.com", macIsDark: true, pageIsLight: nil))
        #expect(!settings.isDark(host: "a.com", macIsDark: false, pageIsLight: true))
        settings.autoDarken = false
        #expect(!settings.isDark(host: "a.com", macIsDark: true, pageIsLight: true))
        // A site's choice holds whatever the Mac and the setting say.
        settings.setMode(.dark, for: "a.com")
        #expect(settings.isDark(host: "a.com", macIsDark: false, pageIsLight: false))
        settings.autoDarken = true
        settings.setMode(.light, for: "a.com")
        #expect(!settings.isDark(host: "a.com", macIsDark: true, pageIsLight: true))
    }

    @Test func darkReaderIsOnlyNeededWhenAPageCanBeDark() {
        var settings = DarkPagesSettings()
        #expect(settings.needsScript(macIsDark: true))
        #expect(!settings.needsScript(macIsDark: false))
        settings.setMode(.light, for: "example.com")
        #expect(!settings.needsScript(macIsDark: false))
        settings.setMode(.dark, for: "example.org")
        #expect(settings.needsScript(macIsDark: false))
        settings.setMode(nil, for: "example.org")
        settings.autoDarken = false
        #expect(!settings.needsScript(macIsDark: true))
    }

    @Test func settingsSurviveAndDefaultToAuto() throws {
        var settings = DarkPagesSettings(autoDarken: false)
        settings.setMode(.light, for: "b.com")
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(DarkPagesSettings.self, from: data) == settings)
        let empty = try JSONDecoder().decode(DarkPagesSettings.self, from: Data("{}".utf8))
        #expect(empty.autoDarken)
        #expect(empty.sites.isEmpty)
    }

    @Test func freshLightSitesOnly() {
        let now = Date()
        var detections = DarkPagesDetections()
        detections.record(host: "www.light.com", isLight: true, at: now)
        detections.record(host: "dark.com", isLight: false, at: now)
        detections.record(host: "old.com", isLight: true, at: now.addingTimeInterval(-DarkPagesDetections.freshFor - 1))
        #expect(detections.freshLightSites(now: now) == ["light.com"])
        #expect(detections.isLight(host: "light.com") == true)
        #expect(detections.isLight(host: "dark.com") == false)
        #expect(detections.isLight(host: "new.com") == nil)
        detections.record(host: "light.com", isLight: false, at: now)
        #expect(detections.freshLightSites(now: now).isEmpty)
    }

    @Test func detectionsKeepTheMostRecent() {
        let start = Date(timeIntervalSince1970: 0)
        var detections = DarkPagesDetections()
        for n in 0...DarkPagesDetections.limit {
            detections.record(host: "site\(n).com", isLight: true, at: start.addingTimeInterval(Double(n)))
        }
        #expect(detections.entries.count == DarkPagesDetections.limit)
        #expect(detections.entries["site0.com"] == nil)
        #expect(detections.entries["site\(DarkPagesDetections.limit).com"] != nil)
    }

    @Test func pageConfigIsTheJSONTheScriptReads() throws {
        var settings = DarkPagesSettings(autoDarken: true)
        settings.setMode(.dark, for: "a.com")
        var detections = DarkPagesDetections()
        detections.record(host: "b.com", isLight: true)
        let config = DarkPagesPageConfig(settings: settings, detections: detections)
        #expect(config.json == #"{"auto":true,"light":["b.com"],"sites":{"a.com":"dark"}}"#)
    }
}
