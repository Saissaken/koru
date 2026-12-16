#if DEBUG
import AppKit
import BrowserCore
import FeatureKit
import Foundation
import Network
import WebEngine
import WebKit

/// Launch with `-SmokeTest YES` to drive the real app end to end and exit with 0 or 1.
/// CI uses it so every change is checked in a running browser, not only compiled.
@MainActor
enum SmokeTest {
    /// Benchmarks, screenshots and the walkthrough use the same throwaway storage, so they start from a first launch too.
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "SmokeTest") || PerformanceRun.isRequested || UXScreenshots.isRequested || Walkthrough.isRequested
    }

    static func storageDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SmokeTest-\(UUID().uuidString)", isDirectory: true)
    }

    static func run(model: BrowserModel, agentServer: AgentServer) {
        Task { @MainActor in
            do {
                try await check(model: model)
                try await checkWindowChrome(model: model)
                try await checkAgents(model: model, server: agentServer)
                try await checkAgentProfile(model: model)
                try checkWhatsNew(model: model)
                try await checkOnboarding(model: model)
                try await checkReleaseNotesLook(model: model)
                try await checkPageTools(model: model)
                try await checkFindAndPDF(model: model)
                try await checkPrivate(model: model)
                try await checkHTTPSUpgrade(model: model)
                try await checkDeveloper(model: model)
                try await checkHostilePage(model: model)
                try await checkSiteSecurity(model: model)
                try await checkWebCompatibility(model: model)
                try await checkWebPlatform(model: model)
                try await checkAssistant(model: model)
                say("SMOKE OK")
                exit(0)
            } catch {
                say("SMOKE FAILED: \(error)")
                exit(1)
            }
        }
    }

    /// The lock: HTTPS is secure with a certificate, HTTP warns, a bad certificate is refused and named.
    private static func checkSiteSecurity(model: BrowserModel) async throws {
        func info() async throws -> SiteInfo {
            let text = try await model.run(CommandInvocation(.siteInfo)).text
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(SiteInfo.self, from: Data(text.utf8))
        }
        try await model.run(CommandInvocation(.tabsNew, ["text": .string("https://example.com")]))
        try await waitUntil("example.com loads over HTTPS") { model.tabs.selectedID.flatMap(model.state(of:))?.isLoading == false && model.tabs.selected?.displayTitle == "Example Domain" }
        let secure = try await info()
        try expect(secure.connection == .secure, "an HTTPS site is secure (\(secure.connection))")
        try expect(secure.certificate?.subject.isEmpty == false, "site.info names who the certificate was issued to")
        try expect(model.isSiteInfoShown, "site.info from the command bar shows the popover")
        model.isSiteInfoShown = false

        // Privacy: tracking parameters come off, and macOS 27 sends Global Privacy Control.
        // In a tab of its own, closed after, so the HTTP check below starts as it did before.
        try await model.run(CommandInvocation(.tabsNew, ["text": .string("https://example.com/?utm_source=koru&fbclid=smoke")]))
        try await waitUntil("a link with tracking parameters loads without them") { model.selectedPage?.webView.url?.absoluteString == "https://example.com/" }
        let gpc = try await model.selectedPage?.webView.evaluateJavaScript("navigator.globalPrivacyControl === true") as? Bool
        try expect(gpc == WebEngine.sendsGlobalPrivacyControl, "Global Privacy Control matches what this macOS supports (\(WebEngine.sendsGlobalPrivacyControl))")
        if let preferences = model.selectedPage?.webView.configuration.preferences {
            let near60 = WebEngine.rendersNear60FPS(preferences)
            say("  · pages draw near 60 fps: \(near60.map { String($0) } ?? "not in this WebKit")")
            try expect(near60 != false, "pages draw near 60 fps on 120 Hz displays")
        }
        if let privacyTab = model.tabs.selectedID {
            try await model.run(CommandInvocation(.tabsClose, ["id": .string(privacyTab.uuidString)]))
        }

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("http://example.com/")]))
        try await waitUntil("an HTTP address loads") {
            guard let state = model.tabs.selectedID.flatMap(model.state(of:)) else { return false }
            return !state.isLoading && state.url?.host == "example.com"
        }
        let plain = try await info()
        // WebKit may upgrade a known site to HTTPS on its own; then the lock must say secure.
        let scheme = model.selectedPage?.webView.url?.scheme ?? ""
        say("    HTTP page ended at \(model.selectedPage?.webView.url?.absoluteString ?? "nothing")")
        try expect(plain.connection == (scheme == "http" ? .notSecure : .secure), "the lock matches the address's scheme (\(scheme): \(plain.connection))")

        // CI serves a self-signed certificate on this Mac (`-SmokeBadCertificateURL`), so the check
        // doesn't depend on a site on the internet.
        let badCertificate = UserDefaults.standard.string(forKey: "SmokeBadCertificateURL") ?? "https://expired.badssl.com"
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string(badCertificate)]))
        try await waitUntil("a certificate WebKit doesn't trust is refused") { model.tabs.selectedID.flatMap(model.state(of:))?.certificateProblem != nil }
        let broken = try await info()
        try expect(broken.connection == .certificateError && broken.certificateProblem != nil, "the address warns about the bad certificate (\(broken.certificateProblem.map { String($0.rawValue) } ?? "none"))")
        try await model.run(CommandInvocation(.siteVisitAnyway))
        try await waitUntil("Visit Anyway opens the site and the lock still warns") {
            model.tabs.selectedID.flatMap(model.state(of:))?.security == .certificateBypassed
        }

        do {
            try await model.run(CommandInvocation(.tabsOpen, ["text": .string("file:///etc/hosts")]), from: .agent("Smoke"))
            try expect(false, "agents can't open files")
        } catch is CommandError {
            try expect(true, "agents can't open files")
        }
        model.closeSelected()
    }

    /// Unbuffered, so a run that CI stops still shows how far it got.
    static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static func check(model: BrowserModel) async throws {
        try expect(model.tabs.isEmpty && model.commandBar?.mode == .newTab, "first launch opens the command bar, no blank tab")

        try perform(model, "example.com", expecting: "open")
        try await waitUntil("example.com loads") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.newTab()
        try expect(model.commandBar != nil, "⌘T opens the command bar")
        let typing = try? await waitUntil("the search field has the keyboard", timeout: .seconds(3)) {
            NSApp.windows.contains { $0.firstResponder is NSTextView && $0.isVisible }
        }
        say("  · ⌘T search field focused: \(typing != nil)")
        try perform(model, "swift concurrency", expecting: "search")
        try expect(model.tabs.tabs.count == 2, "a search from ⌘T opens a new tab")
        try await waitUntil("search goes to Google") { model.tabs.selected?.url?.host?.contains("google") == true }

        model.newTab()
        try perform(model, "example", expecting: "tab")
        try expect(model.tabs.selected?.displayTitle == "Example Domain" && model.tabs.tabs.count == 2, "typing a tab's name switches to it")

        model.openCommandBar(.currentTab)
        try expect(model.commandBar?.initialText == "https://example.com/", "⌘L starts from the current address")
        model.dismissCommandBar()

        model.settings.isSidebarVisible = false
        model.settings.sidebarPosition = .trailing
        model.settings.isSidebarVisible = true

        model.closeSelected()
        try expect(model.tabs.selected?.url?.host?.contains("google") == true, "closing returns to the previous tab")
        model.reopenClosedTab()
        try expect(model.tabs.tabs.count == 2, "⌘⇧T reopens the tab")

        try await checkFeatures(model: model)
        try await checkDarkPages(model: model)
        try await checkAdBlock(model: model)
        try await checkExtensions(model: model)
        try await checkDownloads(model: model)
        try await checkCookieBanners(model: model)
        try await checkWebRTCProtection(model: model)
        try await checkHideElements(model: model)
        try await checkCommands(model: model)
        try await checkShortcuts(model: model)
        try await checkPermissions(model: model)
        try await checkHistory(model: model)
        try await checkSplit(model: model)
        try await checkFavoritesAndSleep(model: model)
        try await checkProfiles(model: model)
        try await checkReorder(model: model)
        try await checkSiteRules(model: model)
        try await checkFreezeWatchdog(model: model)
        try await checkBackgroundThrottling(model: model)
    }

    /// No title bar: the window buttons sit in the sidebar's top row on either side, only that row
    /// drags the window, and the quit and swipe settings are commands.
    private static func checkWindowChrome(model: BrowserModel) async throws {
        guard let controller = NSApp.windows.lazy.compactMap({ $0.windowController as? BrowserWindowController }).first,
              let window = controller.window else { return try expect(false, "the browser window is open") }
        try expect(!window.isMovableByWindowBackground, "dragging in the sidebar doesn't move the window")
        model.settings.isSidebarVisible = true
        model.settings.sidebarPosition = .leading
        try await waitUntil("window buttons sit in a left sidebar") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX < BrowserLayoutView.defaultSidebarWidth / 2
        }
        try expect(controller.chrome.topRowHeight <= 40, "the sidebar's top row is no taller than the window buttons need")
        model.settings.sidebarPosition = .trailing
        try await waitUntil("window buttons move into a right sidebar") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX > window.frame.width - BrowserLayoutView.defaultSidebarWidth
        }
        window.setContentSize(NSSize(width: window.frame.width + 40, height: window.frame.height))
        try await waitUntil("they stay there after a resize") {
            guard let frame = controller.closeButtonFrame else { return false }
            return frame.minX > window.frame.width - BrowserLayoutView.defaultSidebarWidth
        }
        model.settings.sidebarPosition = .leading
        try await model.run(CommandInvocation(.sidebarToggle))
        try await waitUntil("hiding the sidebar hides the window buttons") { window.standardWindowButton(.closeButton)?.isHidden == true }
        controller.setSidebarPeeking(true)
        try await waitUntil("the pointer at the edge shows the sidebar and the buttons") {
            controller.chrome.isSidebarPeeking && window.standardWindowButton(.closeButton)?.isHidden == false
        }
        controller.setSidebarPeeking(false)
        try await waitUntil("they hide again when it leaves") { window.standardWindowButton(.closeButton)?.isHidden == true }
        try await model.run(CommandInvocation(.sidebarToggle))
        try expect(model.settings.isSidebarVisible && !controller.chrome.isSidebarPeeking, "showing the sidebar ends the peek")

        let confirms = model.settings.confirmsQuit
        try expect(confirms, "⌘Q asks before quitting by default")
        try await model.run(CommandInvocation(.settingsConfirmQuit))
        try expect(model.settings.confirmsQuit != confirms, "settings.confirmQuit toggles")
        try await model.run(CommandInvocation(.settingsConfirmQuit, ["enabled": .boolean(true)]))
        try expect(model.settings.confirmsQuit, "settings.confirmQuit enabled=true turns it on")

        try await model.run(CommandInvocation(.settingsSwipeNavigation, ["enabled": .boolean(false)]))
        try await waitUntil("swipe off reaches the page") { controller.swipesOnFocusedPage == false }
        try await model.run(CommandInvocation(.settingsSwipeNavigation))
        try await waitUntil("swipe on again") { controller.swipesOnFocusedPage == true }
        try expect(model.suggestions(for: "swipe").contains { $0.id.hasPrefix("command:settings.swipeNavigation") }, "⌘T finds the swipe setting")

        try expect(model.settings.searchesByMeaning, "search by meaning is on by default")
        let status = try await model.run(CommandInvocation(.searchMeaningStatus)).text
        try expect(status.contains("\"indexedPages\""), "search.meaningStatus answers JSON")
        try await model.run(CommandInvocation(.searchMeaning, ["enabled": .boolean(false)]))
        let relatedWhenOff = await model.relatedSuggestions(for: "anything at all")
        try expect(relatedWhenOff.isEmpty, "search by meaning off finds nothing")
        try await model.run(CommandInvocation(.searchMeaning))
        try expect(model.settings.searchesByMeaning, "search.meaning toggles back on")
        // Natural-language commands: a setting, and a clear refusal where Apple's model isn't there (CI).
        try await model.run(CommandInvocation(.settingsNaturalLanguage, ["enabled": .boolean(false)]))
        try expect(!model.settings.naturalLanguageCommands, "settings.naturalLanguageCommands turns it off")
        try expect(!model.suggestions(for: "close all youtube tabs").contains(where: \.isAsk), "no Ask row while it's off")
        try await model.run(CommandInvocation(.settingsNaturalLanguage))
        try expect(model.settings.naturalLanguageCommands, "and toggles it back on")
        if !OnDeviceModel.isAvailable {
            let refused = (try? await model.run(CommandInvocation(.commandBarAsk, ["text": .string("close this tab")]))) == nil
            try expect(refused && !model.assistant.isActive, "commandBar.ask refuses without Apple Intelligence and leaves the bar alone")
        }
    }

    private static func checkFeatures(model: BrowserModel) async throws {
        guard let dark = model.features.first(where: { $0.id == "dark-pages" }) else { return try expect(false, "dark pages is built in") }
        try await waitUntil("enabled features install their scripts") { model.installedScriptCount > 0 }
        // Other features (the ad blocker's counter) keep their scripts, so compare with the count before.
        let installed = model.installedScriptCount
        model.setEnabled(dark, false)
        try await waitUntil("turning a feature off removes its scripts") { model.installedScriptCount < installed }
        model.setEnabled(dark, true)
        try await waitUntil("turning it back on reinstalls them") { model.installedScriptCount == installed }
        // Reported, not checked: whether a page holds an article depends on the page.
        do {
            let result = try await model.run(CommandInvocation(.readerToggle))
            say("  · reader.toggle: \(result.text)")
        } catch {
            say("  · reader.toggle failed: \(error)")
        }
    }

    /// Chrome extensions: built in, listed, and free while none is installed.
    private static func checkExtensions(model: BrowserModel) async throws {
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
    private static func checkAdBlock(model: BrowserModel) async throws {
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
    private static func checkDarkPages(model: BrowserModel) async throws {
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

    /// A page's download and `downloads.start` both land in the Downloads folder, with unique names.
    private static func checkDownloads(model: BrowserModel) async throws {
        func finished(_ count: Int) -> Bool {
            model.downloads.items.count == count && model.downloads.items.allSatisfy { $0.state == .finished }
        }
        let count = model.tabs.tabs.count
        let previous = model.tabs.selectedID

        // A file the page can't show is downloaded instead of failing silently.
        model.openInNewTab(URL(string: "data:application/octet-stream;base64,a29ydQ==")!)
        guard let fileTab = model.tabs.selectedID, fileTab != previous else { return try expect(false, "a tab opens for the file") }
        try await waitUntil("a file the page can't show is downloaded (\(model.downloads.items.map(\.statusText)))") { finished(1) }
        try expect(model.isShowingDownloads, "the downloads panel shows when a download starts")
        guard let first = model.downloads.items.first, let firstFile = first.fileURL else { return try expect(false, "the download has a file") }
        try expect((try? String(contentsOf: firstFile, encoding: .utf8)) == "koru", "the file has the page's bytes (\(firstFile.lastPathComponent))")
        model.close(fileTab)
        if let previous { model.select(previous) }
        try expect(model.tabs.tabs.count == count, "the file's tab closes")

        try await model.run(CommandInvocation(.downloadsStart, ["url": .string("https://example.com/")]))
        try await waitUntil("downloads.start downloads an address") { finished(2) }
        guard let page = model.downloads.items.first?.fileURL else { return try expect(false, "downloads.start saves a file") }
        try expect((try? String(contentsOf: page, encoding: .utf8))?.contains("Example Domain") == true, "the saved page is complete")
        try expect((model.downloads.items.first?.receivedBytes ?? 0) > 0, "a finished download knows its size")

        model.showDownloads(false)
        try await model.run(CommandInvocation(.downloadsStart, ["url": .string("https://example.com/")]), from: .agent("Smoke"))
        let deadline = ContinuousClock.now + .seconds(30)
        while !finished(3), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(200)) }
        try expect(finished(3), "agents can download (\(model.downloads.items.map { "\($0.fileName) \($0.state.rawValue) \($0.statusText)" }))")
        try expect(!model.isShowingDownloads, "an agent's download doesn't open the panel")
        try expect(model.downloads.items[0].fileName != model.downloads.items[1].fileName, "the same file twice gets a new name (\(model.downloads.items[0].fileName))")

        let list = try await model.run(CommandInvocation(.downloadsList), from: .agent("Smoke")).text
        try expect(list.contains(first.id.uuidString) && list.contains("\"finished\""), "downloads.list returns them as JSON")
        do {
            try await model.run(CommandInvocation(.downloadsCancel, ["id": .string(first.id.uuidString)]))
            try expect(false, "a finished download can't be cancelled")
        } catch is CommandError {}
        do {
            try await model.run(CommandInvocation(.downloadsOpen, ["id": .string(first.id.uuidString)]), from: .agent("Smoke"))
            try expect(false, "agents can't open files")
        } catch is CommandError {}

        try perform(model, "downloads", expecting: "command")
        try await waitUntil("⌘T Downloads shows the panel") { model.isShowingDownloads }
        try expect(model.suggestions(for: "open download").contains { $0.id.hasPrefix("command:downloads.open") }, "⌘T can open a download")
        let before = model.downloads.items.map(\.id)
        try expect(model.suggestions(for: "watch this page").contains { $0.id.hasPrefix("command:watch.add") }, "⌘T can watch a page")
        try await model.run(CommandInvocation(.downloadsClear))
        try expect(model.downloads.items.isEmpty && FileManager.default.fileExists(atPath: page.path), "downloads.clear empties the list and keeps the files")
        try expect(model.toast?.actionTitle != nil, "clearing downloads shows Undo")
        try await model.run(CommandInvocation(.toastUndo))
        try expect(model.downloads.items.map(\.id) == before && model.toast == nil, "Undo puts the downloads back in order")
        try await model.run(CommandInvocation(.downloadsClear))
        try expect(model.downloads.items.isEmpty, "downloads.clear clears again after Undo")
        model.showDownloads(false)

        // Where files go: a folder Koru may write to works by path, a relative one is refused, the default resets.
        let chosen = model.directory.appendingPathComponent("Chosen Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string(chosen.path)]))
        try expect(model.settings.downloadLocation != nil, "settings.downloadFolder sets a folder")
        do {
            try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string("relative/folder")]))
            try expect(false, "a relative download folder is refused")
        } catch is CommandError {}
        try await model.run(CommandInvocation(.settingsDownloadFolder, ["path": .string(model.downloadManager.defaultFolder.path)]))
        try expect(model.settings.downloadLocation == nil, "the Downloads folder is the default again")
        let asks = model.settings.asksWhereToSave
        try await model.run(CommandInvocation(.settingsAskWhereToSave))
        try expect(model.settings.asksWhereToSave != asks, "settings.askWhereToSave toggles")
        try await model.run(CommandInvocation(.settingsAskWhereToSave, ["enabled": .boolean(false)]))
        try expect(!model.settings.asksWhereToSave, "settings.askWhereToSave enabled=false turns it off")
    }

    /// Loads a page with a Cookiebot banner: Autoconsent finds it through Cookiebot's page API
    /// (a snippet Koru runs in the page) and clicks Decline. Then a site is skipped and rejected again.
    private static func checkCookieBanners(model: BrowserModel) async throws {
        struct Entry: Decodable {
            var site: String
            var cmp: String
            var outcome: String
        }
        struct Status: Decodable {
            var isEnabled: Bool
            var engine: String
            var recent: [Entry]
            var skippedSites: [String]
        }
        func status() async throws -> Status {
            try JSONDecoder().decode(Status.self, from: Data(try await model.run(CommandInvocation(.cookieBannersStatus)).text.utf8))
        }
        try expect(model.features.contains { $0.id == "cookie-banners" }, "cookie banner rejection is built in")
        let initial = try await status()
        try expect(initial.isEnabled && initial.engine.hasPrefix("DuckDuckGo Autoconsent"), "it's on by default, with Autoconsent bundled (\(initial.engine))")

        // Loaded as if from an https site, so no server or network is needed.
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("about:blank"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab opens for the test page") }
        let webView = model.page(for: tab).webView
        // Let the blank page finish first, so it can't replace the test page.
        let ready = ContinuousClock.now + .seconds(5)
        while webView.isLoading, ContinuousClock.now < ready { try await Task.sleep(for: .milliseconds(100)) }
        webView.loadHTMLString(cookieBannerPage, baseURL: URL(string: "https://cookie-banner-test.example/"))
        try await waitUntil("the test page loads") { webView.title == "Cookie banner test" && !webView.isLoading }
        let world = await evaluate("typeof koruCookieBanners + ' ' + typeof webkit.messageHandlers.koruCookieBanners", in: webView, world: .world(name: "koru.cookie-banners"))
        try expect(world == "object object", "Autoconsent runs in its own script world (\(world))")
        let deadline = ContinuousClock.now + .seconds(20)
        var current = try await status()
        while !current.recent.contains(where: { $0.outcome == "rejected" }), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(300))
            current = try await status()
        }
        let seen = current.recent.map { "\($0.site) \($0.cmp) \($0.outcome)" }
        let inPage = await evaluate("document.getElementById('state').textContent + ' declined=' + Cookiebot.declined", in: webView, world: .page)
        let engineState = await evaluate("typeof koruAutoconsent === 'object' ? JSON.stringify(koruAutoconsent.state) : 'not started: ' + globalThis.koruCookieBannersError", in: webView, world: .world(name: "koru.cookie-banners"))
        let probe = await callAsync("return await webkit.messageHandlers.koruCookieBanners.postMessage({type: 'eval', code: '(() => !!window.Cookiebot)()'})",
                                    in: webView, world: .world(name: "koru.cookie-banners"))
        try expect(current.recent.contains { $0.site == "cookie-banner-test.example" && $0.cmp == "Cybotcookiebot" && $0.outcome == "rejected" },
                   "a Cookiebot banner is rejected (reported: \(seen); page: \(inPage); eval probe: \(probe); state: \(engineState))")
        let page = try await model.run(CommandInvocation(.pageRead, ["id": .string(tab.uuidString)])).text
        try expect(page.contains("Declined"), "Decline was clicked in the page")
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(tab.uuidString)]))
        try expect(model.tabs.tabs.count == count, "the test page closes")

        try await model.run(CommandInvocation(.cookieBannersToggleForSite, ["site": .string("www.example.com"), "enabled": .boolean(false)]))
        let skipped = try await status().skippedSites
        try expect(skipped == ["example.com"], "cookieBanners.toggleForSite leaves a site alone")
        try await model.run(CommandInvocation(.cookieBannersToggleForSite, ["site": .string("example.com")]))
        let after = try await status().skippedSites
        try expect(after.isEmpty, "running it again rejects banners there again")
        try expect(model.suggestions(for: "cookie banners").contains { $0.id.hasPrefix("command:cookieBanners.toggleForSite") }, "⌘T finds cookie banners")
    }

    /// Runs JavaScript and describes the result, for checks and failure messages.
    private static func evaluate(_ source: String, in webView: WKWebView, world: WKContentWorld) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.evaluateJavaScript(source, in: nil, in: world) { result in
                switch result {
                case .success(let value): continuation.resume(returning: "\(value)")
                case .failure(let error): continuation.resume(returning: "error: \(error.localizedDescription)")
                }
            }
        }
    }

    private static func callAsync(_ body: String, in webView: WKWebView, world: WKContentWorld) async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            webView.callAsyncJavaScript(body, arguments: [:], in: nil, in: world) { result in
                switch result {
                case .success(let value): continuation.resume(returning: "\(value)")
                case .failure(let error): continuation.resume(returning: "error: \(error)")
                }
            }
        }
    }

    /// Cookiebot's page API, as far as Autoconsent's rule uses it, and its dialog.
    private static let cookieBannerPage = """
    <!doctype html><html><head><title>Cookie banner test</title><script>
    window.Cookiebot = { hasResponse: false, dialog: { visible: true }, declined: false };
    </script></head><body><p id="state">Waiting</p>
    <div id="CybotCookiebotDialog" style="position:fixed;bottom:0;left:0;right:0;height:120px;background:#eee">
    We use cookies <button id="CybotCookiebotDialogBodyButtonDecline" onclick="Cookiebot.declined = true; Cookiebot.hasResponse = true; Cookiebot.dialog.visible = false; document.getElementById('CybotCookiebotDialog').remove(); document.getElementById('state').textContent = 'Declined'">Decline</button>
    </div></body></html>
    """

    /// The same commands agents use over MCP, and the command bar running them.
    private static func checkCommands(model: BrowserModel) async throws {
        let visible = model.settings.isSidebarVisible
        try perform(model, "toggle sidebar", expecting: "command")
        try await waitUntil("the command bar runs commands") { model.settings.isSidebarVisible != visible }
        try await model.run(CommandInvocation(.sidebarToggle))
        try expect(model.settings.isSidebarVisible == visible, "commands run directly too")

        let suggestions = model.suggestions(for: "dark")
        try expect(suggestions.contains { $0.id.hasPrefix("command:features.toggle") }, "features can be turned off from the command bar")

        let list = try await model.run(CommandInvocation(.tabsList)).text
        try expect(list.contains("https://example.com/") && list.contains("\"isSelected\""), "tabs.list returns the tabs as JSON")

        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]))
        try expect(model.tabs.tabs.count == count + 1, "tabs.open opens a new tab")
        guard let opened = model.tabs.selectedID?.uuidString else { return try expect(false, "a tab is selected") }
        try await model.run(CommandInvocation(.tabsClose, ["id": .string(opened)]))
        try expect(model.tabs.tabs.count == count, "tabs.close closes it by id")

        do {
            try await model.run(CommandInvocation("tabs.fly"))
            try expect(false, "unknown commands fail")
        } catch let error as CommandError {
            try expect(error == .unknownCommand("tabs.fly"), "unknown commands fail")
        }
        try await checkSettings(model: model)
        let all = try await model.run(CommandInvocation(.commandsList)).text
        try expect(model.commands.descriptors.allSatisfy { all.contains("\"\($0.id.rawValue)\"") }, "commands.list lists every command")
    }

    /// Visited pages: found by ⌘T once their tab is closed, searchable by agents, cleared by you.
    private static func checkHistory(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]))
        try await waitUntil("example.org loads") { model.tabs.selected?.url?.host == "example.org" && model.tabs.selected?.displayTitle == "Example Domain" }
        model.closeSelected()
        let found = try await model.run(CommandInvocation(.historySearch, ["query": .string("example")])).text
        try expect(found.contains("https://example.com/") && found.contains("https://example.org/"), "history.search finds visited pages")
        let closed = model.suggestions(for: "example").map(\.id)
        try expect(closed.contains("history:https://example.org/"), "⌘T offers a visited page that isn't open")
        try expect(!closed.contains("history:https://example.com/"), "⌘T doesn't offer history for an open tab")
        try await model.run(CommandInvocation(.historyClear))
        let empty = try await model.run(CommandInvocation(.historySearch)).text
        try expect(!empty.contains("example"), "history.clear forgets every page")
    }

    /// Tabs side by side: opened from ⌘T, swapped, focused, resized, kept awake and closed.
    private static func checkSplit(model: BrowserModel) async throws {
        guard model.tabs.tabs.count >= 2, let first = model.tabs.selectedID else { return try expect(false, "two tabs are open for the split") }
        let count = model.tabs.tabs.count
        try perform(model, "split view", expecting: "command")
        try await waitUntil("⌘T runs Split View") { model.tabs.visibleSplit != nil }
        guard let split = model.tabs.visibleSplit else { return }
        try expect(split.leading == first && model.tabs.visibleIDs.count == 2, "the current tab goes left, the tab used last goes right")

        try await model.run(CommandInvocation(.splitSwap))
        try expect(model.tabs.visibleSplit?.leading == split.trailing && model.tabs.selectedID == first, "split.swap swaps the sides")
        try await model.run(CommandInvocation(.splitFocusOther))
        try expect(model.tabs.selectedID == split.trailing && model.tabs.visibleSplit != nil, "split.focusOther focuses the other side")

        let before = model.tabs.visibleSplit?.widths ?? []
        try await model.run(CommandInvocation(.splitResize, ["by": .integer(10)]))
        try expect(model.tabs.visibleSplit?.widths != before, "split.resize moves the divider from the keyboard")
        try await model.run(CommandInvocation(.splitResize))
        try expect(model.tabs.visibleSplit?.widths == [0.5, 0.5], "split.resize without a place evens the tabs out")

        for id in model.tabs.visibleIDs { _ = model.page(for: id) }
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(model.awakePageCount >= model.tabs.visibleIDs.count, "every tab of a split stays awake")

        do {
            try await model.run(CommandInvocation(.splitClose), from: .agent("Smoke"))
            try expect(false, "agents can't change the split")
        } catch is CommandError {
            try expect(true, "agents can't change the split")
        }
        try await model.run(CommandInvocation(.splitClose))
        try expect(model.tabs.split == nil && model.tabs.tabs.count == count, "split.close goes back to one tab and keeps both")
    }

    /// Agents work in the background, can be followed and stopped, and reach Koru over the local socket.
    private static func checkAgents(model: BrowserModel, server: AgentServer) async throws {
        let agent = CommandSource.agent("Smoke")
        let userTab = model.tabs.selectedID
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]), from: agent)
        try expect(model.tabs.tabs.count == count + 1 && model.tabs.selectedID == userTab, "an agent's tab opens in the background")
        guard let agentTab = model.agent.focus else { return try expect(false, "the agent has a tab") }

        let page = try await model.run(CommandInvocation(.pageRead), from: agent).text
        try expect(page.contains("Example Domain"), "page.read returns the agent tab's text")
        try expect(page.contains("\"untrusted\" : true"), "page.read marks the text as the website's")
        if let userTab {
            let listed = try await model.run(CommandInvocation(.tabsList), from: agent).text
            try expect(!listed.contains(userTab.uuidString), "agents don't list the user's tabs")
            do {
                try await model.run(CommandInvocation(.pageRead, ["id": .string(userTab.uuidString)]), from: agent)
                try expect(false, "agents can't read a tab the user didn't share")
            } catch is CommandError {
                try expect(true, "agents can't read a tab the user didn't share")
            }
            try await model.run(CommandInvocation(.agentsShareTab, ["id": .string(userTab.uuidString)]))
            _ = try await model.run(CommandInvocation(.pageRead, ["id": .string(userTab.uuidString)]), from: agent)
            try expect(true, "agents can read a tab the user shared")
            try await model.run(CommandInvocation(.agentsUnshareTab, ["id": .string(userTab.uuidString)]))
            try expect(!model.agent.mayUse(userTab), "agents.unshareTab takes it back")
        }

        try await model.run(CommandInvocation(.agentsFollow))
        try expect(model.tabs.selectedID == agentTab, "Follow shows the agent's tab")
        try await model.run(CommandInvocation(.agentsFollow))
        if let userTab { model.select(userTab) }

        try await model.run(CommandInvocation(.agentsStop))
        do {
            try await model.run(CommandInvocation(.tabsList), from: agent)
            try expect(false, "a stopped agent is refused")
        } catch is CommandError {
            try expect(true, "a stopped agent is refused")
        }
        try await model.run(CommandInvocation(.agentsResume))
        do {
            try await model.run(CommandInvocation(.agentsResume), from: agent)
            try expect(false, "agents can't run user-only commands")
        } catch is CommandError {
            try expect(true, "agents can't run user-only commands")
        }

        // Over the socket, as the koru helper does.
        let client = model.allowAgent(named: "Smoke")
        server.start()
        try await waitUntil("the agent server listens on 127.0.0.1", timeout: .seconds(5)) { server.isReady }
        let refused = try await SocketClient.exchange([#"{"token":"wrong"}"#])
        try expect(refused.first?.contains(#""ok":false"#) == true, "a wrong token is refused (\(refused))")
        let lines = try await SocketClient.exchange([
            #"{"token":"\#(client.token)"}"#,
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"tabs_list","arguments":{}}}"#,
        ])
        try expect(lines.count == 3 && lines[0].contains(#""ok":true"#), "the right token is accepted (\(lines.prefix(1)))")
        try expect(lines[2].contains("example.org") && lines[2].contains(#"\"isAgentTab\" : true"#), "MCP tools/call works over the socket")
        model.revokeAgent(client.id)
        server.stop()

        try await model.run(CommandInvocation(.tabsClose, ["id": .string(agentTab.uuidString)]), from: agent)
        try expect(model.tabs.tabs.count == count, "the agent closes its tab")
    }

    /// With a profile of their own, agents never see or touch the user's tabs; Follow goes there.
    private static func checkAgentProfile(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        let userProfile = model.activeProfile.id
        let userTabs = model.tabs.tabs.map(\.id)
        let userSelected = model.tabs.selectedID

        try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("new")]))
        guard let agentProfile = model.agentProfile else { return try expect(false, "agents.profile new makes an agent profile") }
        try expect(model.activeProfile.id == userProfile && agentProfile.id != userProfile, "a new agent profile doesn't switch yours")

        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.org"), "newTab": .boolean(true)]), from: agent)
        try expect(model.tabs.tabs.map(\.id) == userTabs && model.tabs.selectedID == userSelected, "an agent in its own profile leaves your tabs alone")
        let listed = try await model.run(CommandInvocation(.tabsList), from: agent).text
        try expect(listed.contains("example.org") && !userTabs.contains { listed.contains($0.uuidString) }, "agents list only their profile's tabs")
        let page = try await model.run(CommandInvocation(.pageRead), from: agent).text
        try expect(page.contains("Example Domain"), "page.read works in the agent profile")

        do {
            try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("active")]), from: agent)
            try expect(false, "agents can't change their profile")
        } catch is CommandError {
            try expect(true, "agents can't change their profile")
        }

        try await model.run(CommandInvocation(.agentsFollow))
        try expect(model.activeProfile.id == agentProfile.id && model.tabs.selectedID == model.agent.focus, "Follow shows the agent profile")
        try await model.run(CommandInvocation(.agentsFollow))
        model.switchProfile(to: userProfile)

        try await model.run(CommandInvocation(.agentsProfile, ["profile": .string("active")]))
        try expect(model.agentProfile == nil && model.agent.focus == nil, "agents go back to the active profile")
        await model.deleteProfile(agentProfile.id)
    }

    /// Keys run commands; changing them over MCP updates the menus, and a reset brings the defaults back.
    private static func checkShortcuts(model: BrowserModel) async throws {
        func chord(_ text: String) -> KeyChord { KeyChord(parsing: text)! }
        func menuItem(_ invocation: CommandInvocation, in menu: NSMenu? = NSApp.mainMenu) -> NSMenuItem? {
            for item in menu?.items ?? [] {
                if item.representedObject as? CommandInvocation == invocation { return item }
                if let found = menuItem(invocation, in: item.submenu) { return found }
            }
            return nil
        }
        try expect(model.shortcuts.invocation(for: chord("cmd+t")) == CommandInvocation(.tabsNew), "⌘T runs New Tab")
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent == "r", "the menu shows ⌘R for Reload Page")
        try await model.run(CommandInvocation(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+shift+k")]))
        try expect(model.shortcuts.invocation(for: chord("shift+cmd+k")) == CommandInvocation(.tabsCopyLink), "shortcuts.set adds a key")
        do {
            try await model.run(CommandInvocation(.shortcutsSet, ["command": .string("tabs.copyLink"), "key": .string("cmd+t")]))
            try expect(false, "a key another command uses fails without takeOver")
        } catch is CommandError {}
        try await model.run(CommandInvocation(.shortcutsRemove, ["command": .string("page.reload")]))
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent.isEmpty == true, "the menu drops a removed key")
        let list = try await model.run(CommandInvocation(.shortcutsList))
        try expect(list.text.contains("tabs.copyLink") && list.text.contains("shift+cmd+k"), "shortcuts.list shows the new key")
        try await model.run(CommandInvocation(.shortcutsReset))
        try expect(model.shortcuts.changed.isEmpty, "shortcuts.reset brings every default back")
        try expect(menuItem(CommandInvocation(.pageReload))?.keyEquivalent == "r", "and the menu shows ⌘R again")
        try await checkTabKeys(model: model)
    }

    /// ⌘1 goes to the first tab in the sidebar; ⌃Tab, tapped, goes back to the tab before and again returns.
    private static func checkTabKeys(model: BrowserModel) async throws {
        guard let original = model.tabs.selectedID, let first = model.listedTabs.first?.id,
              let invocation = model.shortcuts.invocation(for: KeyChord(parsing: "cmd+1")!)
        else { return try expect(false, "⌘1 runs a command and the sidebar lists a tab") }
        try await model.run(invocation)
        try expect(model.tabs.selectedID == first, "⌘1 switches to the first tab in the sidebar")
        if model.tabs.tabs.count >= 2 {
            let recent = CommandInvocation(.tabsRecentNext)
            try await model.run(recent)
            try expect(model.tabs.selectedID != first, "⌃Tab switches to the tab used before")
            try await model.run(recent)
            try expect(model.tabs.selectedID == first, "⌃Tab again comes back")
        }
        model.select(original)
    }

    /// Release notes ship in the app and show once per new line, never on a first launch.
    /// Every pane opens from `settings.open`, and the window fits on the screen.
    private static func checkSettings(model: BrowserModel) async throws {
        func settings() -> SettingsWindowController? {
            NSApp.windows.lazy.compactMap { $0.windowController as? SettingsWindowController }.first
        }
        for pane in SettingsPane.allCases {
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string(pane.rawValue)]))
            try await waitUntil("Settings shows \(pane.rawValue)") {
                guard let controller = settings() else { return false }
                return controller.window?.isVisible == true && controller.navigation.pane == pane
            }
        }
        guard let navigation = settings()?.navigation else { return try expect(false, "Settings is open") }
        navigation.goBack()
        try expect(navigation.pane == SettingsPane.allCases.dropLast().last, "Settings › Back returns to the previous pane")
        navigation.goForward()
        try expect(navigation.pane == SettingsPane.allCases.last, "Settings › Forward goes ahead again")
        try checkSystemLook()
        guard let window = settings()?.window, let screen = window.screen ?? NSScreen.main else { return try expect(false, "Settings is open") }
        try expect(window.frame.height <= screen.visibleFrame.height, "Settings fits on the screen")
        do {
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string("nope")]))
            try expect(false, "an unknown pane fails")
        } catch is CommandError {}
        window.close()
    }

    /// Built with the macOS 26 SDK, so a Mac on macOS 26 or later draws Liquid Glass instead of the older look.
    private static func checkSystemLook() throws {
        let sdk = Bundle.main.infoDictionary?["DTSDKName"] as? String ?? ""
        let major = Int(sdk.drop(while: { !$0.isNumber }).prefix(while: \.isNumber)) ?? 0
        try expect(major >= 26, "built with the macOS 26 SDK or later (found \(sdk.isEmpty ? "none" : sdk))")
    }

    /// The welcome tour: a command opens it, Continue walks it, the last page closes it for good.
    private static func checkOnboarding(model: BrowserModel) async throws {
        try expect(model.onboarding == nil, "test runs start without the welcome tour")
        try await model.run(CommandInvocation(.onboardingShow))
        try expect(model.onboarding == .welcome && model.commandBar == nil, "Welcome to Koru opens the tour on its first page")
        for _ in model.onboardingSteps.dropLast() { model.moveOnboarding(by: 1) }
        try expect(model.onboarding == .ready, "Continue walks every page")
        model.moveOnboarding(by: 1)
        try expect(model.onboarding == nil && model.settings.hasCompletedOnboarding, "Start Browsing closes the tour for good")
    }

    private static func checkWhatsNew(model: BrowserModel) throws {
        let bundled = BrowserApplication.bundledReleaseNotes
        try expect(bundled.sections.first?.isUnreleased == true, "RELEASE_NOTES.md is in the app")
        try expect(model.whatsNew.isEmpty, "nothing shows on a first launch")
        _ = model.showWhatsNew()
        try expect(!model.whatsNew.isEmpty, "⌘T What's New shows this build's notes")
        model.dismissWhatsNew()

        let next = ReleaseNotes(markdown: "## Unreleased\n- New: Something brand new.\n" + bundled.sections.flatMap(\.items).map { "- \($0.kind?.rawValue ?? "New"): \($0.text)" }.joined(separator: "\n"))
        model.loadReleaseNotes(next, version: BrowserApplication.version, channel: "nightly")
        try expect(model.whatsNew.map(\.text) == ["Something brand new."], "after an update, only the new lines show")
        model.loadReleaseNotes(next, version: BrowserApplication.version, channel: "nightly")
        try expect(model.whatsNew.isEmpty, "the same build doesn't show them twice")
        try expect(model.celebrations == 0, "no confetti on a first launch or on a relaunch")
    }

    /// Agents find, type, click, scroll and take screenshots in a background tab, and the user's tab never changes.
    private static func checkPageTools(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        let userTab = model.tabs.selectedID
        let count = model.tabs.tabs.count
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]), from: agent)
        guard let tab = model.agent.focus else { return try expect(false, "the agent has a tab for page tools") }
        let page = model.page(for: tab)
        try await waitUntil("the agent's page loads") { page.state.isLoading == false && page.state.url != nil }
        page.webView.loadHTMLString("""
            <!doctype html><title>Page tools</title>
            <h1>Page tools</h1>
            <label for="email">Email</label> <input id="email">
            <button onclick="document.title = 'clicked ' + document.getElementById('email').value">Go</button>
            <a href="https://example.org/" target="_blank">Open elsewhere</a>
            <button onclick="setTimeout(() => document.body.insertAdjacentHTML('beforeend', '<p>Arrived late</p>'), 600)">Later</button>
            <div style="height: 5000px"></div><p>The end</p>
            """, baseURL: URL(string: "https://example.com/"))
        try await waitUntil("the test page loads") { page.state.title == "Page tools" && !page.state.isLoading }

        func run(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) async throws -> CommandResult {
            try await model.run(CommandInvocation(id, arguments), from: agent)
        }
        let outline = try await run(.pageSnapshot).text
        try expect(outline.contains("heading \\\"Page tools\\\"") && outline.contains("button \\\"Go\\\" [ref=e"),
                   "page.snapshot outlines the page with refs (\(outline.prefix(800)))")
        let found = try await run(.pageFind).text
        try expect(found.contains("\"ref\"") && found.contains("Email"), "page.find lists the fields and buttons (\(found.prefix(300)))")

        let typed = try await run(.pageType, ["field": .string("Email"), "text": .string("agent@example.com")]).text
        try expect(typed.contains("agent@example.com"), "page.type fills a field by its label (\(typed.prefix(300)))")

        _ = try await run(.pageClick, ["text": .string("Go")])
        try await waitUntil("page.click presses a button") { page.state.title == "clicked agent@example.com" }
        try expect(model.tabs.selectedID == userTab, "page tools never change the user's tab")

        let pressed = try await run(.pagePress, ["key": .string("Tab"), "selector": .string("#email")]).text
        try expect(pressed.contains("focused"), "page.press Tab moves the focus (\(pressed.prefix(300)))")
        _ = try await run(.pageClick, ["text": .string("Later")])
        let waited = try await run(.pageWait, ["text": .string("Arrived late")]).text
        try expect(waited.contains("\"found\""), "page.wait sees words that show later (\(waited.prefix(300)))")
        do {
            _ = try await run(.pageWait, ["text": .string("Never shows"), "timeout": .integer(1)])
            try expect(false, "page.wait gives up when time is up")
        } catch let error as CommandError {
            try expect(error.description.contains("didn't show"), "page.wait says what didn't show")
        }

        let scrolled = try await run(.pageScroll, ["direction": .string("bottom")]).text
        try expect(scrolled.contains("\"atBottom\" : true"), "page.scroll reaches the bottom (\(scrolled.prefix(300)))")
        let intoView = try await run(.pageScroll, ["selector": .string("#email")]).text
        try expect(intoView.contains("scrolledTo"), "page.scroll brings an element into view")

        let shot: CommandResult
        do { shot = try await run(.pageScreenshot) } catch { throw Failure(description: "page.screenshot of a background tab failed: \(error)") }
        let jpeg = shot.images.first?.data ?? Data()
        try expect(jpeg.count > 1000 && jpeg.starts(with: [0xFF, 0xD8]), "page.screenshot returns a JPEG of a background tab (\(jpeg.count) bytes)")

        let png: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
        let elementStart = ContinuousClock.now
        let element = try await run(.screenshotCapture, ["mode": .string("element"), "selector": .string("button")])
        let elementPNG = element.images.first?.data ?? Data()
        try expect(elementPNG.starts(with: png), "screenshot.capture mode=element returns a PNG (\(elementPNG.count) bytes, \(ContinuousClock.now - elementStart))")
        try expect(NSPasteboard.general.data(forType: .png) == elementPNG, "screenshot.capture copies the PNG to the clipboard")
        let full = try await run(.screenshotCopyPage)
        let fullPNG = full.images.first?.data ?? Data()
        let fullSize = NSBitmapImageRep(data: fullPNG).map { ($0.pixelsWide, $0.pixelsHigh) } ?? (0, 0)
        try expect(fullPNG.starts(with: png) && fullSize.1 > fullSize.0, "screenshot.copyPage takes the whole long page (\(fullSize.0)×\(fullSize.1))")
        try expect(model.tabs.selectedID == userTab, "screenshots of an agent's tab don't change the user's tab")

        do {
            _ = try await run(.pageClick, ["ref": .string("e999")])
            try expect(false, "an unknown ref is refused")
        } catch let error as CommandError {
            try expect(error.description.contains("page_find"), "an unknown ref is refused with a hint")
        }

        // Links that open a new window stay in the background as agent tabs.
        let before = model.tabs.tabs.count
        _ = try await run(.pageClick, ["text": .string("Open elsewhere")])
        try? await Task.sleep(for: .seconds(1))
        let opened = model.tabs.tabs.count > before
        say("  · a new window from an agent click \(opened ? "opened in the background" : "was blocked")")
        try expect(model.tabs.selectedID == userTab, "a new window from an agent tab doesn't take the user's view")
        for id in model.agent.tabs where model.tabs.tab(id) != nil {
            try await model.run(CommandInvocation(.tabsClose, ["id": .string(id.uuidString)]), from: agent)
        }
        try expect(model.tabs.tabs.count == count, "the agent closes its tabs")
    }

    private static func checkFavoritesAndSleep(model: BrowserModel) async throws {
        guard let example = model.tabs.tabs.first(where: { $0.displayTitle == "Example Domain" }) else {
            return try expect(false, "example tab is open")
        }
        model.addFavorite(example.id)
        try expect(model.favorites.count == 1 && model.isFavorite(example.id), "a tab can be added to favorites")
        model.selectAdjacent(1)
        if model.tabs.selectedID == example.id { model.selectAdjacent(1) }
        model.openFavorite(model.favorites[0])
        try expect(model.tabs.selectedID == example.id && model.tabs.tabs.count == 2, "a favorite goes to its open tab instead of opening another")

        // Wake every tab first, so there is something to put to sleep.
        for tab in model.tabs.tabs { _ = model.page(for: tab.id) }
        // The example tab keeps a sign-in in sessionStorage; the other one gets typed text later.
        guard let other = model.tabs.tabs.first(where: { $0.id != example.id })?.id else { return try expect(false, "a second tab") }
        model.select(other)
        let examplePage = model.page(for: example.id)
        try await waitUntil("the example page is ready") { !examplePage.state.isLoading }
        _ = await examplePage.pageValue("sessionStorage.setItem('koru.signin', 'kept'); return true")
        let awake = model.awakePageCount
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        let after = model.awakePageCount
        try expect(after < awake && after >= 1, "idle tabs go to sleep, the visible one stays awake (\(awake) → \(after))")
        try expect(!model.session.isAwake(example.id), "the example tab sleeps")
        model.select(example.id)
        try await waitUntil("a sleeping tab wakes up when opened") { model.state(of: example.id)?.isLoading == false && model.state(of: example.id)?.url != nil }
        let kept = await model.page(for: example.id).pageValue("return sessionStorage.getItem('koru.signin')")
        try expect(kept == "kept", "a woken tab keeps the sign-in it held in sessionStorage (\(kept ?? "nil"))")

        // Typed, unsent text keeps a tab awake.
        let otherPage = model.page(for: other)
        try await waitUntil("the other tab is ready") { !otherPage.state.isLoading }
        _ = await otherPage.pageValue("const f = document.createElement('textarea'); document.body.appendChild(f); f.value = 'draft'; return true")
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(model.session.isAwake(other), "a tab with typed, unsent text stays awake")
        model.select(other)

        model.toggleFavoriteForSelectedTab()
        model.select(example.id)
        model.toggleFavoriteForSelectedTab()
        try expect(!model.favorites.contains { $0.matches(example.url) }, "⌘D removes a favorite")
    }

    private static func checkReorder(model: BrowserModel) async throws {
        let startProfile = model.activeProfile.id
        model.switchProfile(position: 0)
        guard model.tabs.tabs.count >= 2, let example = model.tabs.tabs.first(where: { $0.displayTitle == "Example Domain" }) else {
            return try expect(false, "two tabs are open to reorder")
        }
        func run(_ id: CommandID, _ arguments: [String: CommandValue]) async throws -> String {
            try await model.run(CommandInvocation(id, arguments)).text
        }

        // Start with every tab in the list: earlier checks can leave a favorite holding one.
        for favorite in model.favorites { model.removeFavorite(favorite.id) }

        // Tabs
        let order = model.tabs.tabs.map(\.id)
        let last = order.count - 1
        let moved = try await run(.tabsMove, ["id": .string(order[0].uuidString), "index": .integer(last)])
        try expect(model.tabs.tabs.last?.id == order[0] && moved.contains(order[0].uuidString), "tabs.move moves a tab")
        do {
            _ = try await run(.tabsMove, ["id": .string(order[0].uuidString), "index": .integer(99)])
            try expect(false, "tabs.move refuses a position past the end")
        } catch is CommandError {
            try expect(true, "tabs.move refuses a position past the end")
        }
        model.moveListedTab(order[0], to: 0)
        try expect(model.tabs.tabs.first?.id == order[0], "dragging a tab to the top moves it there")

        // Favorites hold their own tab, so it shows once.
        let count = model.tabs.tabs.count
        model.addFavorite(example.id)
        try expect(model.favorite(owning: example.id) != nil && !model.listedTabs.contains { $0.id == example.id },
                   "a favorite holds its tab, outside the tab list")
        guard let other = model.tabs.tabs.first(where: { $0.id != example.id }) else { return try expect(false, "a second tab") }
        model.select(other.id)
        model.openFavorite(model.favorites[0])
        model.openFavorite(model.favorites[0])
        try expect(model.tabs.selectedID == example.id && model.tabs.tabs.count == count, "clicking a favorite twice goes to its one tab")
        model.addFavorite(other.id)
        try expect(model.favorites.count == 2 && model.listedTabs.count == count - 2, "both tabs live in favorites")
        let second = model.favorites[1].id
        _ = try await run(.favoritesMove, ["id": .string(second.uuidString), "index": .integer(0)])
        try expect(model.favorites.first?.id == second, "favorites.move reorders favorites")
        for favorite in model.favorites { model.removeFavorite(favorite.id) }
        try expect(model.listedTabs.count == count, "removing favorites puts their tabs back in the list")

        try await checkProfileEdits(model: model, startProfile: startProfile)
    }

    private static func checkProfiles(model: BrowserModel) async throws {
        let personal = model.activeProfile.id
        model.addProfile()
        let work = model.activeProfile.id
        try expect(work != personal && model.tabs.isEmpty && model.commandBar != nil, "a new profile starts empty with the command bar")
        try perform(model, "example.com", expecting: "open")
        try await waitUntil("the new profile loads its own page") { model.tabs.selected?.displayTitle == "Example Domain" }

        model.switchProfile(position: 0)
        try expect(model.activeProfile.id == personal && model.tabs.tabs.count == 2, "⌃1 goes back to the first profile and its tabs")

        guard let backup = model.exportBackup(of: work) else { return try expect(false, "export a profile") }
        let imported = try model.importBackup(backup.encoded())
        try expect(model.activeProfile.id == imported.id && model.tabs.tabs.count == 1, "importing a backup adds a profile with its tabs")

        await model.deleteProfile(imported.id)
        try expect(model.profiles.profile(imported.id) == nil && model.profiles.profiles.count == 2, "deleting a profile removes it")
    }

    /// Sites that always open in one profile: typed or opened addresses, and clicked links.
    private static func checkSiteRules(model: BrowserModel) async throws {
        let before = model.activeProfile.id
        model.switchProfile(position: 0)
        let personal = model.activeProfile.id
        guard let work = model.profiles.profiles.first(where: { $0.id != personal }) else { return try expect(false, "a second profile for site rules") }

        try await model.run(CommandInvocation(.sitesSetProfile, ["profile": .string(work.name), "site": .string("www.example.org")]))
        let list = try await model.run(CommandInvocation(.sitesList)).text
        try expect(list.contains("\"example.org\"") && list.contains(work.id.uuidString), "sites.list shows the new rule")
        model.openInNewTab(URL(string: "https://example.org/")!)
        try expect(model.activeProfile.id == work.id && model.tabs.selected?.url?.host == "example.org", "a site with a rule opens in its profile")

        model.switchProfile(to: personal)
        model.go(to: "example.com")
        try await waitUntil("example.com loads in the first profile") {
            model.tabs.selected?.displayTitle == "Example Domain" && model.selectedPage?.state.isLoading == false
        }
        try expect(model.suggestions(for: "always open").contains { $0.id.hasPrefix("command:sites.setProfile") }, "⌘T offers Always Open Site in Profile")
        try await model.run(CommandInvocation(.sitesSetProfile, ["profile": .string(work.id.uuidString), "site": .string("iana.org")]))
        _ = try await model.selectedPage?.webView.evaluateJavaScript("document.querySelector('a').click(); true")
        try await waitUntil("a clicked link to a site with a rule opens in its profile") {
            model.activeProfile.id == work.id && model.tabs.selected?.url?.host?.hasSuffix("iana.org") == true
        }
        model.switchProfile(to: personal)
        try expect(model.tabs.selected?.url?.host == "example.com", "the page with the link stays where it was")

        try await model.run(CommandInvocation(.sitesClearProfile, ["site": .string("example.org")]))
        try await model.run(CommandInvocation(.sitesClearProfile, ["site": .string("iana.org")]))
        try expect(model.siteRules.rules.isEmpty, "sites.clearProfile removes rules")
        model.switchProfile(to: before)
    }

    /// Types into the command bar and presses Enter on the first suggestion, as a person would.
    static func perform(_ model: BrowserModel, _ text: String, expecting kind: String) throws {
        guard let first = model.suggestions(for: text).first else { return try expect(false, "suggestions for \(text)") }
        try expect(first.id.hasPrefix(kind + ":"), "\"\(text)\" suggests \(kind) first")
        model.perform(first)
        try expect(model.commandBar == nil, "Enter closes the command bar")
    }

    /// A tiny line-based client for the agent socket.
    enum SocketClient {
        static func exchange(_ lines: [String]) async throws -> [String] {
            let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: AgentBridge.port)!, using: .tcp)
            connection.start(queue: .main)
            defer { connection.cancel() }
            var received: [String] = []
            var buffer = Data()
            for line in lines {
                try await send(Data((line + "\n").utf8), on: connection)
                while !buffer.contains(UInt8(ascii: "\n")) {
                    let chunk = try await receive(on: connection)
                    if chunk.isEmpty { return received }
                    buffer.append(chunk)
                }
                let newline = buffer.firstIndex(of: UInt8(ascii: "\n"))!
                received.append(String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self))
                buffer = Data(buffer[buffer.index(after: newline)...])
            }
            return received
        }

        private static func send(_ data: Data, on connection: NWConnection) async throws {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error { c.resume(throwing: error) } else { c.resume() }
                })
            }
        }

        private static func receive(on connection: NWConnection) async throws -> Data {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, any Error>) in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, error in
                    if let error { c.resume(throwing: error) } else { c.resume(returning: data ?? Data()) }
                }
            }
        }
    }

    /// Safari's user agent by default, Chrome on one site, native error pages, and Back after a nap.
    private static func checkWebCompatibility(model: BrowserModel) async throws {
        func userAgent(_ id: Tab.ID) async -> String {
            await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
                model.page(for: id).webView.evaluateJavaScript("navigator.userAgent") { result, _ in
                    continuation.resume(returning: result as? String ?? "")
                }
            }
        }
        model.openInNewTab(URL(string: "https://example.com/")!)
        guard let id = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("example.com loads") { model.state(of: id)?.title == "Example Domain" && model.state(of: id)?.isLoading == false }
        let safari = await userAgent(id)
        try expect(safari.hasSuffix("Version/\(WebEngine.safariVersion) Safari/605.1.15"), "sites see this Mac's Safari: \(safari)")

        // FairPlay (Netflix, Spotify) through EME. Reported, not required: CI Macs are virtual machines.
        let fairPlay = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let script = """
            try {
              await navigator.requestMediaKeySystemAccess('com.apple.fps', [{ initDataTypes: ['sinf', 'skd'],
                videoCapabilities: [{ contentType: 'video/mp4; codecs="avc1.42E01E"' }] }]);
              return 'available';
            } catch (error) { return 'unavailable: ' + error.name; }
            """
            model.page(for: id).webView.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { result in
                continuation.resume(returning: (try? result.get()) as? String ?? "no answer")
            }
        }
        say("  · FairPlay DRM (com.apple.fps): \(fairPlay)")

        try await model.run(CommandInvocation(.userAgentSetForSite, ["identity": .string("chrome")]))
        try await waitUntil("presenting as Chrome reloads the page") { model.state(of: id)?.isLoading == false && model.state(of: id)?.title == "Example Domain" }
        try await Task.sleep(for: .milliseconds(500))
        let chrome = await userAgent(id)
        try expect(chrome.contains("Chrome/") && !chrome.contains("Version/"), "userAgent.setForSite presents as Chrome on the site: \(chrome)")
        let status = try await model.run(CommandInvocation(.userAgentStatus)).text
        try expect(status.contains("\"currentIdentity\" : \"chrome\"") && status.contains("example.com"), "userAgent.status shows the site's choice")
        try expect(model.suggestions(for: "present as").contains { $0.id.hasPrefix("command:userAgent.") }, "⌘T finds Present As")
        try await model.run(CommandInvocation(.userAgentSetForSite, ["identity": .string("default"), "site": .string("example.com")]))
        try expect(model.settings.userAgents.sites.isEmpty, "default removes the site's choice")

        // Back history survives the tab going to sleep.
        try await waitUntil("the page settles") { model.state(of: id)?.isLoading == false }
        model.go(to: "https://example.com/?second")
        try await waitUntil("a second page loads, Back is possible") { model.state(of: id)?.canGoBack == true && model.state(of: id)?.isLoading == false }
        // .invalid never resolves (RFC 2606), so this fails fast and the same everywhere.
        model.openInNewTab(URL(string: "https://koru-smoke-test.invalid/")!)
        guard let failing = model.tabs.selectedID else { return try expect(false, "a tab opens") }
        try await waitUntil("a site that doesn't exist shows an error page", timeout: .seconds(60)) { model.state(of: failing)?.failure != nil }
        let failure = model.state(of: failing)?.failure ?? ""
        try expect(failure == "hostNotFound", "the error page says the site wasn't found (\(failure))")
        try expect(model.state(of: failing)?.url?.host == "koru-smoke-test.invalid", "the error page keeps the address that failed")
        model.page(for: failing).reload()
        try await waitUntil("Try Again shows the error again, still on the address", timeout: .seconds(60)) {
            model.state(of: failing)?.failure == "hostNotFound" && model.state(of: failing)?.isLoading == false
        }

        await model.hibernateIdleTabs(now: Date().addingTimeInterval(24 * 3600))
        try expect(!model.isAwake(id), "the first tab went to sleep")
        model.select(id)
        try await waitUntil("after waking, Back still works") { model.state(of: id)?.canGoBack == true && model.state(of: id)?.isLoading == false }
        try expect(model.state(of: id)?.url?.query == "second", "it wakes on the page it was on")
        try await checkHistoryAndLinks(model: model, tab: id)
        model.close(failing)
        model.close(id)
    }

    /// Holding Back lists the earlier page and jumps to it; pointing at a link reports its address.
    private static func checkHistoryAndLinks(model: BrowserModel, tab id: Tab.ID) async throws {
        let history = try await model.run(CommandInvocation(.pageHistory)).text
        try expect(history.contains("\"offset\" : -1"), "page.history lists the page before")
        try expect(model.commandEntries.contains { $0.invocation.id == .pageGoToHistory }, "⌘T offers Back to the earlier page")
        let page = model.page(for: id)
        var hovered: URL?
        let previous = page.onLinkHover
        page.onLinkHover = { hovered = $0 }
        _ = try await page.webView.evaluateJavaScript("document.querySelector('a').dispatchEvent(new MouseEvent('mouseover', {bubbles: true})); true")
        try await waitUntil("pointing at a link reports its address") { hovered != nil }
        page.onLinkHover = previous
        try await model.run(CommandInvocation(.pageGoToHistory, ["offset": .integer(-1)]))
        try await waitUntil("page.goToHistory goes back") { model.state(of: id)?.url?.query == nil && model.state(of: id)?.isLoading == false }
    }

    static func expect(_ condition: Bool, _ what: String) throws {

        say(condition ? "  ✓ \(what)" : "  ✗ \(what)")
        if !condition { throw Failure(description: what) }
    }

    static func waitUntil(_ what: String, timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { try expect(false, what) }
            try await Task.sleep(for: .milliseconds(200))
        }
        try expect(true, what)
    }
}
#endif
