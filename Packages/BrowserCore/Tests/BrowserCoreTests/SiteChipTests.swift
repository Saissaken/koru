import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteChipTests {
    private let apple = SiteChip.Site(label: "apple.com", isWarning: false)
    private let bank = SiteChip.Site(label: "bank.com", isWarning: false)
    private let bankOverHTTP = SiteChip.Site(label: "bank.com", isWarning: true)

    private func shows(_ site: SiteChip.Site?, after previous: SiteChip.Site?, _ trigger: SiteChip.Trigger = .navigation,
                       sidebarVisible: Bool = false, fullScreenVideo: Bool = false) -> Bool {
        SiteChip.shows(site: site, previous: previous, trigger: trigger, sidebarVisible: sidebarVisible, fullScreenVideo: fullScreenVideo)
    }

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
        #expect(SiteChip.site(for: URL(string: address), security: .local) == nil)
    }

    @Test func siteCarriesTheWarning() {
        #expect(SiteChip.site(for: URL(string: "http://bank.com/login"), security: .notSecure) == bankOverHTTP)
        #expect(SiteChip.site(for: URL(string: "https://bank.com/"), security: .secure) == bank)
        #expect(SiteChip.site(for: nil, security: .noPage) == nil)
    }

    @Test func navigationShowsOnlyForAnotherSite() {
        #expect(shows(apple, after: bank))
        #expect(shows(apple, after: nil))
        #expect(!shows(bank, after: bank))
    }

    @Test func navigationShowsWhenTheSameSiteTurnsUnsafe() {
        #expect(shows(bankOverHTTP, after: bank))
        #expect(!shows(bankOverHTTP, after: bankOverHTTP))
        #expect(!shows(bank, after: bankOverHTTP))
    }

    @Test func tabSwitchShowsEvenForTheSameSite() {
        #expect(shows(bank, after: bank, .tabSwitch))
    }

    @Test(arguments: [SiteChip.Trigger.navigation, .tabSwitch])
    func neverWithTheSidebarOrFullScreenVideoOrNoSite(trigger: SiteChip.Trigger) {
        #expect(!shows(apple, after: bank, trigger, sidebarVisible: true))
        #expect(!shows(apple, after: bank, trigger, fullScreenVideo: true))
        #expect(!shows(nil, after: bank, trigger))
    }

    @Test func staysTwoSeconds() {
        #expect(SiteChip.shownFor == .seconds(2))
    }
}
