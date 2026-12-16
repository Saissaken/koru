import Foundation
import Testing
@testable import BrowserCore

@Suite struct SidebarWidthTests {
    @Test func defaultIs240() {
        #expect(BrowserSettings().sidebarWidth == 240)
    }

    @Test func staysInRange() {
        var settings = BrowserSettings()
        settings.sidebarWidth = 90
        #expect(settings.sidebarWidth == 200)
        settings.sidebarWidth = 5000
        #expect(settings.sidebarWidth == 420)
        settings.sidebarWidth = 301.6
        #expect(settings.sidebarWidth == 302)
        settings.sidebarWidth = .nan
        #expect(settings.sidebarWidth == 240)
    }

    @Test func savedAndRestored() throws {
        var settings = BrowserSettings()
        settings.sidebarWidth = 310
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.sidebarWidth == 310)
    }

    @Test func oldSettingsGetTheDefault() throws {
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(decoded.sidebarWidth == 240)
    }

    @Test func outOfRangeFileIsClamped() throws {
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"sidebarWidth": 9}"#.utf8))
        #expect(decoded.sidebarWidth == 200)
    }
}
