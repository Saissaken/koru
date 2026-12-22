#if DEBUG
import AppKit
import BrowserCore
import FeatureKit
import Foundation
import WebEngine
import WebKit

/// Built-in features: turning them off and on, Chrome extensions, the ad blocker and dark pages.
extension SmokeTest {
    static func checkFeatures(model: BrowserModel) async throws {
        try await waitUntil("enabled features install their scripts") { model.session.installedScriptCount > 0 }
        // Some features add scripts only when a page needs them (dark pages only while the Mac is in
        // Dark Mode), so turn off each feature in turn until one takes its scripts away. Other
        // features keep theirs, so compare with the count before.
        let installed = model.session.installedScriptCount
        var turnedOff: (any BrowserFeature)?
        for feature in model.features where model.isEnabled(feature) {
            model.setEnabled(feature, false)
            for _ in 0..<15 where model.session.installedScriptCount >= installed {
                try await Task.sleep(for: .milliseconds(200))
            }
            if model.session.installedScriptCount < installed {
                turnedOff = feature
                break
            }
            model.setEnabled(feature, true)
        }
        try expect(turnedOff != nil, "turning a feature off removes its scripts")
        if let turnedOff { model.setEnabled(turnedOff, true) }
        try await waitUntil("turning it back on reinstalls them") { model.session.installedScriptCount == installed }
        // Reported, not checked: whether a page holds an article depends on the page.
        do {
            let result = try await model.run(CommandInvocation(.readerToggle))
            say("  · reader.toggle: \(result.text)")
        } catch {
            say("  · reader.toggle failed: \(error)")
        }
    }

    /// Chrome extensions: built in, listed, and free while none is installed.
    static func checkExtensions(model: BrowserModel) async throws {
        try expect(model.features.contains { $0.id == "extensions" }, "Chrome extensions are built in")
        let list = try await model.run(CommandInvocation(.extensionsList)).text
        try expect(list.hasPrefix("["), "extensions.list answers with JSON (\(list.prefix(80)))")
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab is open") }
        let page = model.page(for: tab)
        // With no extension installed, pages skip the controller: it costs page loads and memory.
        try expect(page.webView.configuration.webExtensionController == nil, "pages skip the extension controller while none is installed")
        do {
            _ = try await model.run(CommandInvocation(.extensionsUse, ["extension": .string("nothing-installed")]))
            try expect(false, "extensions.use refuses an unknown extension")
        } catch is CommandError {}
    }

    /// Downloads EasyList and EasyPrivacy, has WebKit compile them, and turns blocking off and on for a site.
    static func checkAdBlock(model: BrowserModel) async throws {
        struct Status: Decodable {
            var isEnabled: Bool
            var state: String
            var ruleCount: Int
            var allowedSites: [String]
        }
        func status() async throws -> Status {
            try JSONDecoder().decode(Status.self, from: Data(try await model.run(CommandInvocation(.adblockStatus)).text.utf8))
        }
        try expect(model.features.contains { $0.id == "adblock" }, "the ad blocker is built in")
        let initial = try await status()
        try expect(initial.isEnabled, "the ad blocker is on by default")
        let deadline = ContinuousClock.now + .seconds(180)
        var current = try await status()
        while current.state == "loading", ContinuousClock.now < deadline {
            try await Task.sleep(for: .seconds(1))
            current = try await status()
        }
        try expect(current.state == "ready", "filter lists download and compile (state: \(current.state))")
        try expect(current.ruleCount > 10_000, "filter lists hold thousands of rules (\(current.ruleCount))")

        try await model.run(CommandInvocation(.adblockToggleForSite, ["site": .string("www.example.com"), "enabled": .boolean(false)]))
        let allowed = try await status()
        try expect(allowed.allowedSites == ["example.com"], "adblock.toggleForSite allows a site")
        try await model.run(CommandInvocation(.adblockToggleForSite, ["site": .string("example.com")]))
        let after = try await status()
        try expect(after.allowedSites.isEmpty && after.state == "ready", "running it again blocks ads there again")
        try expect(model.suggestions(for: "ads").contains { $0.id.hasPrefix("command:adblock.toggleForSite") }, "⌘T finds the ad blocker")
    }

    /// The automatic setting and a site's choice, which reaches the open page without a reload.
    static func checkDarkPages(model: BrowserModel) async throws {
        struct Status: Decodable {
            var autoDarken: Bool
            var site: String?
            var siteChoice: String?
            var isDarkOnPage: Bool?
            var sites: [String: String]
        }
        func status() async throws -> Status {
            try JSONDecoder().decode(Status.self, from: Data(try await model.run(CommandInvocation(.darkPagesStatus)).text.utf8))
        }
        let initial = try await status()
        try expect(initial.autoDarken, "light pages are darkened by default")
        try await model.run(CommandInvocation(.darkPagesAuto, ["enabled": .boolean(false)]))
        let off = try await status()
        try expect(!off.autoDarken, "darkPages.auto turns it off")
        try await model.run(CommandInvocation(.darkPagesAuto))
        let on = try await status()
        try expect(on.autoDarken, "running it again turns it on")

        try await model.run(CommandInvocation(.darkPagesToggleForSite, ["site": .string("www.example.org"), "enabled": .boolean(true)]))
        let chosen = try await status()
        try expect(chosen.sites["example.org"] == "dark", "a site's choice is stored")
        try await model.run(CommandInvocation(.darkPagesResetSite, ["site": .string("example.org")]))
        let reset = try await status()
        try expect(reset.sites["example.org"] == nil, "darkPages.resetSite forgets it")

        if let site = reset.site {
            try await model.run(CommandInvocation(.darkPagesToggleForSite, ["enabled": .boolean(true)]))
            let deadline = ContinuousClock.now + .seconds(15)
            var dark = try await status()
            while dark.isDarkOnPage != true, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(200))
                dark = try await status()
            }
            try expect(dark.isDarkOnPage == true, "⇧⌘D darkens the open page without a reload")
            try await model.run(CommandInvocation(.darkPagesToggleForSite))
            let light = try await status()
            try expect(light.siteChoice == "light" && light.isDarkOnPage == false, "⇧⌘D again shows \(site) as it is (choice \(light.siteChoice ?? "none"), dark \(String(describing: light.isDarkOnPage)))")
            try await model.run(CommandInvocation(.darkPagesResetSite))
        }
        try expect(model.suggestions(for: "dark mode").contains { $0.id.hasPrefix("command:darkPages.toggleForSite") }, "⌘T finds dark mode for the site")
    }
}
#endif
