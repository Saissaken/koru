import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteChipTests {
    @Test(arguments: [
        ("https://www.apple.com/store", "apple.com"),
        ("http://example.com:8080/a", "example.com:8080"),
        ("https://github.com/Saissaken/koru", "github.com"),
    ])
    func labelIsTheHost(address: String, expected: String) {
        #expect(SiteChip.label(for: URL(string: address)) == expected)
    }

    @Test(arguments: ["about:blank", "data:text/html,hi", "file:///Users/me/a.html"])
    func noLabelWithoutASite(address: String) {
        #expect(SiteChip.label(for: URL(string: address)) == nil)
    }

    @Test func noLabelWithoutAPage() {
        #expect(SiteChip.label(for: nil) == nil)
    }

    @Test func navigationShowsOnlyForAnotherSite() {
        #expect(SiteChip.shows(label: "b.com", previous: "a.com", trigger: .navigation, sidebarVisible: false, fullScreenVideo: false))
        #expect(SiteChip.shows(label: "a.com", previous: nil, trigger: .navigation, sidebarVisible: false, fullScreenVideo: false))
        #expect(!SiteChip.shows(label: "a.com", previous: "a.com", trigger: .navigation, sidebarVisible: false, fullScreenVideo: false))
    }

    @Test func tabSwitchShowsEvenForTheSameSite() {
        #expect(SiteChip.shows(label: "a.com", previous: "a.com", trigger: .tabSwitch, sidebarVisible: false, fullScreenVideo: false))
    }

    @Test(arguments: [SiteChip.Trigger.navigation, .tabSwitch])
    func neverWithTheSidebarOrFullScreenVideoOrNoSite(trigger: SiteChip.Trigger) {
        #expect(!SiteChip.shows(label: "b.com", previous: "a.com", trigger: trigger, sidebarVisible: true, fullScreenVideo: false))
        #expect(!SiteChip.shows(label: "b.com", previous: "a.com", trigger: trigger, sidebarVisible: false, fullScreenVideo: true))
        #expect(!SiteChip.shows(label: nil, previous: "a.com", trigger: trigger, sidebarVisible: false, fullScreenVideo: false))
    }

    @Test func staysTwoSeconds() {
        #expect(SiteChip.shownFor == .seconds(2))
    }
}
