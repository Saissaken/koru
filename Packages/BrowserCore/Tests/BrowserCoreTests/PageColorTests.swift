import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageColorTests {
    let blue = PageColor(red: 0.1, green: 0.3, blue: 0.9)

    @Test func theSidebarTakesThePageColorOnlyWhenAsked() {
        #expect(PageColor.sidebar(page: blue, enabled: true, isPrivate: false, isDark: false) == blue)
        #expect(PageColor.sidebar(page: blue, enabled: false, isPrivate: false, isDark: false) == nil)
        #expect(PageColor.sidebar(page: blue, enabled: true, isPrivate: true, isDark: false) == nil)
        #expect(PageColor.sidebar(page: nil, enabled: true, isPrivate: false, isDark: false) == nil)
        #expect(PageColor.sidebar(page: PageColor(red: 1, green: 0, blue: 0, alpha: 0.2), enabled: true, isPrivate: false, isDark: false) == nil)
    }

    @Test func colorsThatWouldDimTheTextAreLeftOut() {
        let black = PageColor(red: 0, green: 0, blue: 0), white = PageColor(red: 1, green: 1, blue: 1)
        #expect(PageColor.sidebar(page: black, enabled: true, isPrivate: false, isDark: false) == nil)
        #expect(PageColor.sidebar(page: black, enabled: true, isPrivate: false, isDark: true) == black)
        #expect(PageColor.sidebar(page: white, enabled: true, isPrivate: false, isDark: true) == nil)
        #expect(PageColor.sidebar(page: white, enabled: true, isPrivate: false, isDark: false) == white)
        #expect(blue.luminance > 0.05 && blue.luminance < 0.8)
    }

    @Test func componentsStayInRange() {
        let color = PageColor(red: 2, green: -1, blue: .nan, alpha: 5)
        #expect(color == PageColor(red: 1, green: 0, blue: 0, alpha: 1))
    }

    @Test func theSettingIsOffByDefaultAndSaved() throws {
        #expect(!BrowserSettings().sidebarUsesPageColor)
        var settings = BrowserSettings()
        settings.sidebarUsesPageColor = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.sidebarUsesPageColor)
    }
}
