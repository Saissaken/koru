#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Smoke checks for the browser basics: developer tools, HTTPS first, site permissions, find and
/// PDF, and private windows.
extension SmokeTest {
    /// The console lines and requests agents read with page.console and page.network, Empty Caches,
    /// responsive design mode and Disable Caches.
    static func checkDeveloper(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab for the console check") }
        let page = model.page(for: tab)
        try await waitUntil("example.com loads for the console") { page.state.title == "Example Domain" && !page.state.isLoading }
        _ = await page.pageValue("console.log('koru smoke', { ok: true }); console.error('koru oops'); return true")
        try await waitUntil("console lines arrive") { (model.session.consoleLogs[tab]?.entries.count ?? 0) >= 2 }
        let all = try await model.run(CommandInvocation(.pageConsole)).text
        try expect(all.contains("koru smoke"), "page.console shows console.log (\(all.prefix(300)))")
        let errors = try await model.run(CommandInvocation(.pageConsole, ["level": .string("error"), "clear": .boolean(true)])).text
        try expect(errors.contains("koru oops") && !errors.contains("koru smoke"), "page.console filters by level (\(errors.prefix(300)))")
        try expect(model.session.consoleLogs[tab] == nil, "clear forgets the lines")
        let emptied = try await model.run(CommandInvocation(.devEmptyCaches)).text
        try expect(emptied.contains("empty"), "dev.emptyCaches answers")
        let network = try await model.run(CommandInvocation(.pageNetwork, ["type": .string("navigation")])).text
        let report = try JSONDecoder().decode(NetworkReport.self, from: Data(network.utf8))
        try expect(report.matched == 1 && report.entries.first?.url.contains("example.com") == true && report.entries.first?.status == 200,
                   "page.network lists the page load with its status (\(network.prefix(300)))")
        try await checkResponsiveAndCaches(model: model, tab: tab, page: page)
        model.close(tab)
    }

    /// Responsive design mode: iPhone size and its user agent, and back. Disable Caches on and off.
    private static func checkResponsiveAndCaches(model: BrowserModel, tab: Tab.ID, page: PageController) async throws {
        try await model.run(CommandInvocation(.devResponsive))
        try expect(model.responsiveViewports[tab]?.device == .iPhone, "dev.responsive starts at iPhone size")
        // The page reloads with iPhone Safari's user agent.
        var agent = ""
        for _ in 0..<120 where !agent.contains("iPhone") {
            try await Task.sleep(for: .milliseconds(250))
            agent = await page.pageValue("return navigator.userAgent") ?? ""
        }
        try expect(agent.contains("iPhone"), "dev.responsive asks for mobile pages (\(agent))")
        try await model.run(CommandInvocation(.devResponsive, ["device": .string("off")]))
        try expect(model.responsiveViewports[tab] == nil, "dev.responsive off goes back")
        try await model.run(CommandInvocation(.devDisableCaches, ["on": .boolean(true)]))
        try expect(WebEngine.cachesDisabled && model.areCachesDisabled, "dev.disableCaches turns caches off")
        try await model.run(CommandInvocation(.devDisableCaches))
        try expect(!WebEngine.cachesDisabled, "dev.disableCaches again turns them back on")
    }

    /// Blocking the main thread for 1.2 s shows up in Crash Reports as a freeze, with the command
    /// that ran before it. The watchdog only runs while Koru is the active app.
    static func checkFreezeWatchdog(model: BrowserModel) async throws {
        guard NSApp.isActive else { return say("  · freeze watchdog: skipped, Koru isn't the active app") }
        try await model.run(CommandInvocation(.tabsList))
        try await Task.sleep(for: .seconds(1.5))
        let end = Date().addingTimeInterval(1.2)
        while Date() < end {} // Holds the main thread, like a slow page script or a big save would.
        try await Task.sleep(for: .seconds(0.5))
        let reports = try await model.run(CommandInvocation(.diagnosticsList)).text
        try expect(reports.contains("Freeze") && reports.contains("after tabs.list"), "a main-thread freeze is reported (\(reports.prefix(300)))")
    }

    /// A tab opened in the background for an agent or a feature runs at full speed while hidden,
    /// and is throttled like any hidden page once no agent works.
    static func checkBackgroundThrottling(model: BrowserModel) async throws {
        guard let url = URL(string: "https://example.com/"),
              let page = model.openTab(url, in: model.profiles.activeID, selected: false) else { return try expect(false, "a background tab opens") }
        let controller = model.page(for: page.id)
        try expect(controller.runsWhileHidden, "a background tab for agents runs while hidden")
        await model.hibernateIdleTabs(now: Date().addingTimeInterval(60))
        try expect(!controller.runsWhileHidden, "it's throttled once no agent works (setting it on a live page sticks)")
        model.close(page.id)
    }

    /// An http:// address loads over HTTPS when the site has it; the setting turns that off.
    static func checkHTTPSUpgrade(model: BrowserModel) async throws {
        try expect(model.settings.upgradesToHTTPS, "HTTPS first is on by default")
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("http://example.com/"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID else { return try expect(false, "a tab for the HTTPS check") }
        let page = model.page(for: tab)
        try await waitUntil("http://example.com loads") { page.state.title == "Example Domain" && !page.state.isLoading }
        try expect(page.state.url?.scheme == "https", "http://example.com is upgraded to HTTPS (\(page.state.url?.absoluteString ?? "nil"))")
        // A page's own link stays the page's request: Koru doesn't re-issue it as its own.
        _ = await page.pageValue("location.href = 'http://example.com/?from=page'; return 'ok'")
        try await waitUntil("the page's http link loads") { page.state.url?.query == "from=page" && !page.state.isLoading }
        try expect(page.state.url?.scheme == "http", "a link a page follows isn't re-issued over HTTPS (\(page.state.url?.absoluteString ?? "nil"))")
        try await model.run(CommandInvocation(.settingsHTTPSUpgrade, ["enabled": .boolean(false)]))
        try expect(!model.settings.upgradesToHTTPS, "settings.httpsUpgrade turns it off")
        try await model.run(CommandInvocation(.settingsHTTPSUpgrade))
        try expect(model.settings.upgradesToHTTPS, "running it again turns it back on")
        model.close(tab)
    }

    /// Site permissions through their commands, and web notifications in a real page.
    static func checkPermissions(model: BrowserModel) async throws {
        WebNotificationCenter.shared.deliversToSystem = false
        let before = model.tabs.selectedID
        // An address no earlier check left open: tabs.open goes to a tab already showing the page instead.
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("https://example.com/?permissions"), "newTab": .boolean(true)]))
        guard let tab = model.tabs.selectedID, tab != before else { return try expect(false, "a tab for permissions") }
        let page = model.page(for: tab)
        try await waitUntil("example.com loads for permissions") { page.state.title == "Example Domain" && !page.state.isLoading }
        try expect(model.currentPermissionSite == "example.com", "the current site is example.com (\(model.currentPermissionSite ?? "none"))")
        let polyfill = await page.pageValue("return typeof Notification + ' ' + Notification.permission")
        try expect(polyfill == "function default", "pages get Notification, asking by default (\(polyfill ?? "nil"))")

        func run(_ arguments: [String: CommandValue]) async throws {
            try await model.run(CommandInvocation(.permissionsSet, arguments))
        }
        try await run(["permission": .string("notifications"), "decision": .string("allow")])
        try expect(model.session.permissions.decision(.notifications, for: "example.com") == .allow, "permissions.set allows notifications")
        page.reload()
        try await waitUntil("the page reloads") { !page.state.isLoading }
        try await Task.sleep(for: .milliseconds(300))
        let granted = await page.pageValue("return Notification.permission")
        try expect(granted == "granted", "an allowed site sees granted (\(granted ?? "nil"))")
        // No timer in the page: a CI window can be throttled, which once delayed a 5 s timeout to 9 s.
        _ = await page.pageValue("""
            window.__koruShown = 'pending';
            const n = new Notification('Hello', { body: 'From the smoke test' });
            n.onshow = () => { window.__koruShown = 'shown'; }; n.onerror = () => { window.__koruShown = 'error'; };
            return 'started'
            """)
        try await waitUntil("an allowed site posts a notification", timeout: .seconds(15)) { WebNotificationCenter.shared.posted.last?.title == "Hello" }
        var shown: String?
        for _ in 0..<50 where shown != "shown" {
            shown = await page.pageValue("return window.__koruShown")
            if shown != "shown" { try await Task.sleep(for: .milliseconds(200)) }
        }
        try expect(shown == "shown", "the page hears onshow (\(shown ?? "nil"))")

        try await run(["permission": .string("notifications")])
        try expect(model.session.permissions.decision(.notifications, for: "example.com") == .deny, "permissions.set without a decision toggles to blocked")
        let denied = await page.pageValue("return await Notification.requestPermission()")
        try expect(denied == "denied", "a blocked site is refused without a prompt (\(denied ?? "nil"))")

        let hidden = PermissionRequest(site: "meet.example", permissions: [.camera, .microphone], isVisible: false)
        let refused = await model.session.decide(hidden, in: page.webView)
        try expect(!refused, "a page that isn't on screen is refused without a prompt")
        try await run(["permission": .string("camera"), "decision": .string("allow"), "site": .string("meet.example")])
        try await run(["permission": .string("microphone"), "decision": .string("allow"), "site": .string("meet.example")])
        let allowed = await model.session.decide(hidden, in: page.webView)
        try expect(allowed, "a remembered allow applies without a prompt")

        // A request without a click waits behind the address icon, and a choice answers it.
        let quiet = PermissionRequest(site: "example.com", permissions: [.location], isVisible: true, hasUserGesture: false)
        let waiting = Task { await model.session.decide(quiet, in: page.webView) }
        try await waitUntil("a request without a click waits by the address") { model.waitingPermissionRequest == quiet }
        try await run(["permission": .string("location"), "decision": .string("deny")])
        let quietAnswer = await waiting.value
        try expect(!quietAnswer && model.waitingPermissionRequest == nil, "blocking the site answers the waiting request")

        // Any other request asks in its own tab, in a popover, and answering there answers the page.
        let asked = PermissionRequest(site: "example.com", permissions: [.camera], isVisible: true)
        let asking = Task { await model.session.decide(asked, in: page.webView) }
        try await waitUntil("the tab shows the question") { model.permissionPrompt?.request == asked }
        try await model.run(CommandInvocation(.permissionsAnswerRequest, ["allow": .boolean(false), "remember": .boolean(false)]))
        let askedAnswer = await asking.value
        try expect(!askedAnswer && model.permissionPrompt == nil, "Don't Allow answers the tab's question")

        let listed = try await model.run(CommandInvocation(.permissionsList)).text
        try expect(listed.contains("meet.example") && listed.contains("example.com"), "permissions.list shows the sites")
        try await model.run(CommandInvocation(.permissionsReset, ["site": .string("meet.example")]))
        try await model.run(CommandInvocation(.permissionsReset))
        try expect(model.session.permissions.siteNames.isEmpty, "permissions.reset forgets a site")
        try expect(model.suggestions(for: "allow camera").contains { $0.id.hasPrefix("command:permissions.set") }, "⌘T allows the camera on this site")
        try await checkCamera(model: model, page: page)

        model.close(tab)
        if let before { model.select(before) }
    }

    /// getUserMedia video plays with a real size. CI has no camera, so this uses WebKit's mock
    /// camera when it can and only reports when no camera is there at all.
    static func checkCamera(model: BrowserModel, page: PageController) async throws {
        let result = try await cameraProbe(model: model, page: page)
        say("camera: \(result)")
        if result.hasPrefix("playing") {
            try expect(!result.hasPrefix("playing 0x0"), "camera video has a size while it plays (\(result))")
        }
    }

    /// Allows the camera on the page's site, opens it with getUserMedia (WebKit's mock camera when
    /// the private preference exists) and says what the page got: "playing 640x360 stopped 0x0",
    /// "none NotAllowedError" or "timeout". The site goes back to Ask afterwards.
    static func cameraProbe(model: BrowserModel, page: PageController) async throws -> String {
        let preferences = page.webView.configuration.preferences
        if preferences.responds(to: NSSelectorFromString("_setMockCaptureDevicesEnabled:")) {
            preferences.setValue(true, forKey: "mockCaptureDevicesEnabled")
        }
        try await model.run(CommandInvocation(.permissionsSet, ["permission": .string("camera"), "decision": .string("allow")]))
        let result = await page.pageValue("""
            const timeout = (ms) => new Promise((resolve) => setTimeout(() => resolve('timeout'), ms));
            const run = async () => {
              let stream;
              try { stream = await navigator.mediaDevices.getUserMedia({ video: { width: 640, height: 360 } }); }
              catch (e) { return 'none ' + e.name; }
              const video = document.createElement('video');
              video.autoplay = true; video.muted = true; video.playsInline = true;
              video.srcObject = stream;
              await new Promise((resolve) => { video.onloadedmetadata = resolve; setTimeout(resolve, 5000); });
              const playing = video.videoWidth + 'x' + video.videoHeight;
              stream.getTracks().forEach((t) => t.stop());
              await new Promise((resolve) => setTimeout(resolve, 300));
              return 'playing ' + playing + ' stopped ' + video.videoWidth + 'x' + video.videoHeight;
            };
            return await Promise.race([run(), timeout(10000)]);
            """) ?? "nil"
        try await model.run(CommandInvocation(.permissionsSet, ["permission": .string("camera"), "decision": .string("ask")]))
        return result
    }

    /// ⌘F with text answers whether the page has it; Save as PDF writes a real PDF file.
    static func checkFindAndPDF(model: BrowserModel) async throws {
        try await model.run(CommandInvocation(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)]))
        try await waitUntil("example.com loads for find") { model.tabs.selected?.displayTitle == "Example Domain" && model.selectedPage?.state.isLoading == false }
        let found = try await model.run(CommandInvocation(.pageFindText, ["text": .string("Example")])).text
        try expect(found.contains("\"found\" : true"), "page.findText finds \"Example\" (\(found))")
        let missing = try await model.run(CommandInvocation(.pageFindText, ["text": .string("zqxj-not-on-the-page")])).text
        try expect(missing.contains("\"found\" : false"), "page.findText reports no match (\(missing))")

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("SmokeTest-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: file) }
        let saved = try await model.run(CommandInvocation(.pageSavePDF, ["path": .string(file.path)])).text
        let data = (try? Data(contentsOf: file)) ?? Data()
        try expect(data.starts(with: Array("%PDF".utf8)), "page.savePDF writes a PDF (\(data.count) bytes, \(saved.prefix(200)))")
        try await model.run(CommandInvocation(.tabsClose))
    }

    /// Handoff follows the profile's tab again after private browsing, and the setting turns it off.
    static func checkHandoff(model: BrowserModel, handoff: HandoffPublisher) async throws {
        let expected = Handoff.page(url: model.tabs.selected?.url, title: model.tabs.selected?.title ?? "", isPrivate: false, isEnabled: true)
        try await waitUntil("Handoff offers the profile's tab again") { handoff.offered == expected }
        try await model.run(CommandInvocation(.settingsHandoff, ["enabled": .boolean(false)]))
        try await waitUntil("settings.handoff turns Handoff off") { handoff.offered == nil }
        try await model.run(CommandInvocation(.settingsHandoff))
        try await waitUntil("and toggles it back on") { model.settings.handsOffPages && handoff.offered == expected }
    }

    /// Private browsing: no history, nothing on disk, notifications refused, invisible to agents,
    /// and leaving it discards its tabs and cookies.
    static func checkPrivate(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        let profileTabs = model.tabs.tabs.map(\.id)
        let handoff = HandoffPublisher(model: model)
        do {
            try await model.run(CommandInvocation(.privateOpen), from: agent)
            try expect(false, "agents can't open a private window")
        } catch is CommandError {
            try expect(!model.isPrivate, "agents can't open a private window")
        }

        try await model.run(CommandInvocation(.privateOpen))
        try expect(model.isPrivate && model.tabs.isEmpty && model.commandBar != nil, "private.open shows an empty private window with the command bar")
        try perform(model, "example.net", expecting: "open")
        try await waitUntil("example.net loads privately") { model.tabs.selected?.displayTitle == "Example Domain" }
        guard let privateTab = model.tabs.selectedID else { return try expect(false, "a private tab is open") }
        let page = model.page(for: privateTab)
        try await waitUntil("the private page finishes loading") { !page.state.isLoading }
        let cookie = await page.pageValue("document.cookie = 'koru=private; max-age=3600'; return document.cookie")
        try expect(cookie?.contains("koru=private") == true, "a private page can set a cookie (\(cookie ?? "nil"))")
        let notification = await page.pageValue("return Notification.permission")
        try expect(notification == "denied", "private pages can't show notifications (\(notification ?? "nil"))")
        try expect(handoff.offered == nil, "Handoff never offers a private page")

        let ownHistory = try await model.run(CommandInvocation(.historySearch, ["query": .string("example.net")])).text
        try expect(!ownHistory.contains("example.net"), "a private window keeps no history")
        let agentHistory = try await model.run(CommandInvocation(.historySearch, ["query": .string("example.net")]), from: agent).text
        try expect(!agentHistory.contains("example.net"), "private pages never reach the profile's history")
        let listed = try await model.run(CommandInvocation(.tabsList), from: agent).text
        try expect(!listed.contains(privateTab.uuidString) && !listed.contains("example.net"), "agents can't list private tabs")
        do {
            try await model.run(CommandInvocation(.pageRead, ["id": .string(privateTab.uuidString)]), from: agent)
            try expect(false, "agents can't read a private tab")
        } catch is CommandError {
            try expect(true, "agents can't read a private tab")
        }
        do {
            try await model.run(CommandInvocation(.favoritesToggle))
            try expect(false, "favorites can't be added from a private window")
        } catch is CommandError {
            try expect(model.session.library.favorites.isEmpty, "favorites can't be added from a private window")
        }

        model.saveNow()
        let files = FileManager.default.enumerator(at: model.directory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        let leaks = files.filter { $0.pathExtension == "json" && !$0.path.contains("/Features/") }
            .filter { (try? String(contentsOf: $0, encoding: .utf8))?.contains("example.net") == true }
        try expect(leaks.isEmpty, "nothing private is written to disk (\(leaks.map(\.lastPathComponent)))")

        try await model.run(CommandInvocation(.privateClose))
        try expect(!model.isPrivate && model.tabs.tabs.map(\.id) == profileTabs, "private.close goes back to the profile's tabs")
        try await checkHandoff(model: model, handoff: handoff)
        let after = try await model.run(CommandInvocation(.historySearch, ["query": .string("example.net")])).text
        try expect(!after.contains("example.net"), "the profile's history has no private page")
        do {
            try await model.run(CommandInvocation(.privateClose))
            try expect(false, "private.close needs a private window")
        } catch is CommandError {
            try expect(true, "private.close needs a private window")
        }

        try await model.run(CommandInvocation(.privateOpen))
        try expect(model.isPrivate && model.tabs.isEmpty, "a new private window starts with no tabs")
        try perform(model, "example.net", expecting: "open")
        guard let fresh = model.tabs.selectedID else { return try expect(false, "a fresh private tab is open") }
        let freshPage = model.page(for: fresh)
        try await waitUntil("example.net loads again") { freshPage.state.title == "Example Domain" && !freshPage.state.isLoading }
        let gone = await freshPage.pageValue("return document.cookie")
        try expect(gone?.contains("koru=private") == false, "leaving discarded the private cookies (\(gone ?? "nil"))")
        model.closePrivate()
        try expect(!model.isPrivate && model.tabs.tabs.map(\.id) == profileTabs, "the profile's tabs are untouched")
    }
}
#endif
