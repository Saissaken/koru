import Foundation
import Testing
@testable import BrowserCore

@Suite struct SitePermissionTests {
    @Test func siteOfAddress() {
        #expect(SitePermissionStore.site(of: URL(string: "https://Meet.Google.com/abc")) == "meet.google.com")
        #expect(SitePermissionStore.site(of: URL(string: "https://example.com:443/")) == "example.com")
        #expect(SitePermissionStore.site(of: URL(string: "http://localhost:3000/x")) == "localhost:3000")
        #expect(SitePermissionStore.site(of: URL(string: "file:///tmp/a.html")) == nil)
        #expect(SitePermissionStore.site(of: URL(string: "about:blank")) == nil)
        #expect(SitePermissionStore.site(of: nil) == nil)
    }

    @Test func siteOfSecurityOrigin() {
        #expect(SitePermissionStore.site(host: "Example.com", port: 0, scheme: "https") == "example.com")
        #expect(SitePermissionStore.site(host: "example.com", port: 8443, scheme: "https") == "example.com:8443")
        #expect(SitePermissionStore.site(host: "", port: 0, scheme: "https") == nil)
    }

    @Test func normalizesTypedSites() {
        #expect(SitePermissionStore.normalize(" zoom.us ") == "zoom.us")
        #expect(SitePermissionStore.normalize("https://www.example.com/page") == "www.example.com")
        #expect(SitePermissionStore.normalize("") == nil)
    }

    @Test func remembersAndForgets() {
        var store = SitePermissionStore()
        #expect(store.decision(.camera, for: "zoom.us") == .ask)
        store.set(.camera, .allow, for: "zoom.us")
        store.set(.notifications, .deny, for: "news.example")
        #expect(store.decision(.camera, for: "zoom.us") == .allow)
        #expect(store.decision(.microphone, for: "zoom.us") == .ask)
        #expect(store.siteNames == ["news.example", "zoom.us"])
        store.set(.camera, .ask, for: "zoom.us")
        #expect(store.siteNames == ["news.example"], "a site without choices disappears")
        store.reset("news.example")
        #expect(store.siteNames.isEmpty)
    }

    @Test func survivesJSON() throws {
        var store = SitePermissionStore()
        store.set(.location, .allow, for: "maps.example")
        let data = try JSONEncoder().encode(store)
        #expect(try JSONDecoder().decode(SitePermissionStore.self, from: data) == store)
        #expect(store.infos == [SitePermissionInfo(site: "maps.example", permissions: ["location": .allow])])
    }

    @Test func toggle() {
        var store = SitePermissionStore()
        #expect(store.toggled(.camera, for: "a.example") == .allow)
        store.set(.camera, .allow, for: "a.example")
        #expect(store.toggled(.camera, for: "a.example") == .deny)
        store.set(.camera, .deny, for: "a.example")
        #expect(store.toggled(.camera, for: "a.example") == .allow)
    }

    @Test func requestOutcome() {
        var store = SitePermissionStore()
        let call = PermissionRequest(site: "meet.example", permissions: [.camera, .microphone], isVisible: true)
        #expect(call.outcome(in: store) == .ask)
        store.set(.camera, .allow, for: "meet.example")
        #expect(call.outcome(in: store) == .ask, "both must be allowed to skip the prompt")
        store.set(.microphone, .allow, for: "meet.example")
        #expect(call.outcome(in: store) == .decided(true))
        store.set(.microphone, .deny, for: "meet.example")
        #expect(call.outcome(in: store) == .decided(false), "a block wins")
    }

    @Test func backgroundPagesAreNeverPrompted() {
        var store = SitePermissionStore()
        let hidden = PermissionRequest(site: "x.example", permissions: [.location], isVisible: false)
        #expect(hidden.outcome(in: store) == .decided(false))
        store.set(.location, .allow, for: "x.example")
        #expect(hidden.outcome(in: store) == .decided(true), "a remembered allow still applies")
    }

    @Test func commandsAreDeclared() throws {
        let set = try #require(CommandCatalog.builtIn.first { $0.id == .permissionsSet })
        #expect(set.availableToAgents == false, "agents can't grant themselves the camera")
        #expect(set.choiceArgument?.name == "permission", "the command bar fills the permission")
        let list = try #require(CommandCatalog.builtIn.first { $0.id == .permissionsList })
        #expect(list.availableToAgents)
        let reset = try #require(CommandCatalog.builtIn.first { $0.id == .permissionsReset })
        #expect(reset.availableToAgents == false)
    }

    @Test func websitesPane() {
        #expect(SettingsPane.matching("camera") == [.websites])
        #expect(SettingsPane.matching("notifications") == [.websites])
        #expect(SettingsPane.matching("autoplay") == [.websites])
        #expect(SettingsPane.matching("pop-ups") == [.websites])
    }

    @Test func readsTypedPermissionNames() {
        #expect(SitePermissionStore.permission(named: "camera") == .camera)
        #expect(SitePermissionStore.permission(named: "Pop-ups") == .popups)
        #expect(SitePermissionStore.permission(named: "popup") == .popups)
        #expect(SitePermissionStore.permission(named: "screen sharing") == .screenSharing)
        #expect(SitePermissionStore.permission(named: "screen-sharing") == .screenSharing)
        #expect(SitePermissionStore.permission(named: "screen") == .screenSharing)
        #expect(SitePermissionStore.permission(named: "AUTOPLAY") == .autoplay)
        #expect(SitePermissionStore.permission(named: "notification") == .notifications)
        #expect(SitePermissionStore.permission(named: "") == nil)
        #expect(SitePermissionStore.permission(named: "clipboard") == nil)
    }

    @Test func onlyPromptedPermissionsAsk() {
        #expect(SitePermission.allCases.filter { !$0.asks } == [.popups, .autoplay, .javascript, .cleanLinks])
    }

    @Test func javaScriptRunsUntilBlocked() {
        var store = SitePermissionStore()
        #expect(store.allowsJavaScript(on: "news.example"))
        #expect(store.toggled(.javascript, for: "news.example") == .deny, "on by default, so the toggle turns it off")
        store.set(.javascript, .deny, for: "news.example")
        #expect(!store.allowsJavaScript(on: "news.example"))
        #expect(store.toggled(.javascript, for: "news.example") == .allow)
        store.set(.javascript, .allow, for: "news.example")
        #expect(store.allowsJavaScript(on: "news.example"))
        #expect(store.siteNames.isEmpty, "allowing what is allowed by default stores nothing")
        #expect(SitePolicy.allowsJavaScript(.ask))
        #expect(SitePolicy.allowsJavaScript(.allow))
        #expect(!SitePolicy.allowsJavaScript(.deny))
    }

    @Test func javaScriptNamesAndCommand() throws {
        #expect(SitePermissionStore.permission(named: "JavaScript") == .javascript)
        #expect(SitePermissionStore.permission(named: "js") == .javascript)
        #expect(SitePermissionStore.permission(named: "scripts") == .javascript)
        let command = try #require(CommandCatalog.builtIn.first { $0.id == .siteJavaScript })
        #expect(command.availableToAgents == false, "agents can't turn a site's scripts on or off")
        #expect(command.arguments.map(\.name) == ["site", "enabled"])
        #expect(SettingsPane.matching("javascript") == [.websites])
    }

    @Test func cleanLinksUntilTurnedOff() throws {
        var store = SitePermissionStore()
        #expect(store.cleansLinks(on: "shop.example"))
        #expect(store.toggled(.cleanLinks, for: "shop.example") == .deny, "on by default, so the toggle turns it off")
        store.set(.cleanLinks, .deny, for: "shop.example")
        #expect(!store.cleansLinks(on: "shop.example"))
        #expect(store.cleansLinks(on: "other.example"))
        store.set(.cleanLinks, .allow, for: "shop.example")
        #expect(store.siteNames.isEmpty, "turning it back on stores nothing")
        #expect(SitePermissionStore.permission(named: "clean links") == .cleanLinks)
        #expect(SitePermissionStore.permission(named: "tracking") == .cleanLinks)
        let command = try #require(CommandCatalog.builtIn.first { $0.id == .siteCleanLinks })
        #expect(command.availableToAgents == false, "agents can't turn link cleaning off")
        #expect(command.arguments.map(\.name) == ["site", "enabled"])
        #expect(SettingsPane.matching("clean links") == [.websites])
    }

    @Test func autoplayBlocksSoundByDefault() {
        #expect(SitePolicy.autoplay(.ask) == .allowWithoutSound)
        #expect(SitePolicy.autoplay(.allow) == .allow)
        #expect(SitePolicy.autoplay(.deny) == .deny)
    }

    @Test func popUpsFollowTheSite() {
        #expect(SitePolicy.popUps(.ask) == .default)
        #expect(SitePolicy.popUps(.allow) == .allow)
        #expect(SitePolicy.popUps(.deny) == .block)
        #expect(SitePolicy.opensWindow(.ask, clickedLink: false))
        #expect(!SitePolicy.opensWindow(.deny, clickedLink: false), "blocked even right after a click")
        #expect(SitePolicy.opensWindow(.deny, clickedLink: true), "a clicked target=_blank link is a link")
    }

    @Test func screenSharingNeverFromHiddenPages() {
        #expect(SitePolicy.mayShareScreen(.ask, isVisible: true))
        #expect(SitePolicy.mayShareScreen(.allow, isVisible: true))
        #expect(!SitePolicy.mayShareScreen(.deny, isVisible: true))
        #expect(!SitePolicy.mayShareScreen(.allow, isVisible: false), "an agent's tab never opens the picker")
    }

    @Test func newChoicesAreRememberedAndListed() throws {
        var store = SitePermissionStore()
        store.set(.autoplay, .allow, for: "youtube.com")
        store.set(.popups, .deny, for: "ads.example")
        #expect(store.rules(for: "youtube.com").map(\.permission) == [.autoplay])
        let data = try JSONEncoder().encode(store)
        let decoded = try JSONDecoder().decode(SitePermissionStore.self, from: data)
        #expect(decoded.decision(.popups, for: "ads.example") == .deny)
        #expect(decoded.infos.first { $0.site == "youtube.com" }?.permissions == ["autoplay": .allow])
    }
}
