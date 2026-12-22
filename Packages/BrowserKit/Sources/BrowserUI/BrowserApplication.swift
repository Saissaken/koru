import AppKit
import BrowserCore
import FeatureKit
import Observation

/// App entry point: owns the model and the windows.
@MainActor
public final class BrowserApplication: NSObject, NSApplicationDelegate {
    private var model: BrowserModel?
    /// Every browser window, oldest first (AR-08).
    private var windowControllers: [BrowserWindowController] = []
    /// Windows.json: the windows to open again at the next launch.
    private var windowsStore: JSONFileStore<SavedWindows>?
    private var settingsController: SettingsWindowController?
    private var updater: Updater?
    private var agentServer: AgentServer?
    private var remoteAgentServer: RemoteAgentServer?
    private var crashReporter: CrashReporter?
    private var handoff: HandoffPublisher?
    private var lastChannel: UpdateChannel?
    /// True while Koru clears website data before quitting (`privacy.clearOnQuit`).
    private var isClearingBeforeQuit = false
    /// Links handed over while Koru starts: AppKit delivers them before `applicationDidFinishLaunching`.
    private var launchURLs: [(url: URL, app: String?)] = []

    private let features: [any BrowserFeature]

    init(features: [any BrowserFeature]) {
        self.features = features
    }

    public static func run(features: [any BrowserFeature] = []) {
        AppRollback.waitForReplacedProcess()
        AppResetFlow.finishPending()
        let app = NSApplication.shared
        let delegate = BrowserApplication(features: features)
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        SaveProblemLog.start()
        var storage = Self.storageDirectory()
        var downloadsFolder: URL?
        #if DEBUG
        if SmokeTest.isRequested || ExtensionCheck.isRequested || PerformanceRun.isRequested {
            // A restore launch opens the storage the first benchmark run left (PerformanceRun+Restore).
            storage = PerformanceRun.restoreStorage ?? SmokeTest.storageDirectory()
            downloadsFolder = storage.appendingPathComponent("Downloads", isDirectory: true)
        }
        #endif
        let model = BrowserModel(storageDirectory: storage, features: features, downloadsFolder: downloadsFolder)
        self.model = model
        #if DEBUG
        // Test and benchmark runs start from a clean install, but not in the welcome tour.
        if (SmokeTest.isRequested || PerformanceRun.isRequested) && !UXScreenshots.isRequested {
            model.settings.hasCompletedOnboarding = true
        }
        #endif
        remoteAgentServer = RemoteAgentServer(agents: model.agents)
        NSApp.mainMenu = MainMenu.make(appName: Self.appName)
        MainMenu.apply(model.shortcuts, to: NSApp.mainMenu)
        model.shortcutsDidChange = { MainMenu.apply($0, to: NSApp.mainMenu) }
        registerCommands(model: model)
        let crashReporter = CrashReporter(directory: storage)
        crashReporter.registerCommands(on: model)
        self.crashReporter = crashReporter
        model.loadReleaseNotes(Self.bundledReleaseNotes, version: Self.version, channel: Self.channel)
        model.startProfileLocks()
        model.windowActions = self
        windowsStore = JSONFileStore(url: storage.appendingPathComponent("Windows.json"))
        let savedWindows = windowsStore?.load()
        showMainWindow(slot: savedWindows?.mainSlot(on: model.profiles.activeID) ?? 0, atLaunch: true)
        restoreWindows(savedWindows, model: model)
        handoff = HandoffPublisher(model: model)
        for link in launchURLs { model.openInNewTab(link.url, fromApp: link.app) }
        launchURLs = []
        NSApp.activate()
        let agentServer = AgentServer(agents: model.agents)
        self.agentServer = agentServer
        #if DEBUG
        if PerformanceRun.isRequested { PerformanceRun.run(model: model); return }
        if ExtensionCheck.isRequested { ExtensionCheck.run(model: model); return }
        if SiteSweepRun.isRequested { SiteSweepRun.run(model: model); return }
        if Walkthrough.isRequested { Walkthrough.run(model: model); return }
        if UXScreenshots.isRequested { UXScreenshots.run(model: model); return }
        if SmokeTest.isRequested { SmokeTest.run(model: model, agentServer: agentServer); return }
        #endif
        startUpdater(model: model)
        model.offerImport()
        agentServer.update()
        observeAgentAccess(model: model)
        AppResetFlow.reportProblem()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showMainWindow() }
        return true
    }

    /// With `privacy.clearOnQuit` on, Koru clears website data first, then quits. A store that
    /// doesn't answer in 10 seconds never keeps Koru open.
    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.settings.clearsSiteDataOnQuit else { return .terminateNow }
        guard !isClearingBeforeQuit else { return .terminateLater }
        isClearingBeforeQuit = true
        Task { @MainActor [weak self] in
            await model.clearSiteDataOnQuit()
            self?.finishQuitting()
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            self?.finishQuitting()
        }
        return .terminateLater
    }

    private func finishQuitting() {
        guard isClearingBeforeQuit else { return }
        isClearingBeforeQuit = false
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        saveWindows()
        model?.saveNow()
    }

    public func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// Opens links when the app is the default browser or another app hands one over.
    /// Links from an app with a profile rule open in that profile.
    public func application(_ application: NSApplication, open urls: [URL]) {
        let source = LinkSource.ofCurrentEvent()
        if let source { LinkSource.last = source }
        guard model != nil else { launchURLs += urls.map { ($0, source?.bundleID) }; return }
        showMainWindow()
        for url in urls {
            model?.openInNewTab(url, fromApp: source?.bundleID)
        }
    }

    private func startUpdater(model: BrowserModel) {
        updater = Updater(
            channel: { [weak model] in model?.settings.updateChannel ?? .stable },
            onReady: { [weak model] version, restart in
                model?.updateReady = version
                model?.restartToUpdate = restart
            }
        )
        lastChannel = model.settings.updateChannel
        observeChannel(model: model)
    }

    private func observeChannel(model: BrowserModel) {
        withObservationTracking {
            _ = model.settings.updateChannel
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                if model.settings.updateChannel != lastChannel {
                    lastChannel = model.settings.updateChannel
                    updater?.channelDidChange()
                }
                observeChannel(model: model)
            }
        }
    }

    /// Starts the MCP server when the first app is connected and stops it when the last is revoked.
    private func observeAgentAccess(model: BrowserModel) {
        withObservationTracking {
            _ = model.agents.access
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                agentServer?.dropClients(notIn: model.agents.access)
                agentServer?.update()
                observeAgentAccess(model: model)
            }
        }
    }

    @objc func checkForUpdates(_ sender: Any?) { model?.perform(CommandInvocation(.updatesCheck)) }

    /// ⌘Q. Asks first when the setting is on. Quits from the Dock, logout or an update don't ask.
    @objc func quitAfterAsking(_ sender: Any?) {
        guard let model, model.settings.confirmsQuit else { return NSApp.terminate(sender) }
        let alert = NSAlert()
        alert.messageText = String(localized: "Quit \(Self.appName)?")
        alert.informativeText = String(localized: "Your tabs will be here when you open it again.")
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Don't ask again")
        NSApp.activate()
        // ⌘Q again quits, as in Safari. Return stays on Quit (a button holds one key, so it's a monitor).
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "q" else { return event }
            MainActor.assumeIsolated { NSApp.stopModal(withCode: .alertFirstButtonReturn) }
            return nil
        }
        let response = alert.runModal()
        if let monitor { NSEvent.removeMonitor(monitor) }
        guard response == .alertFirstButtonReturn else { return }
        if alert.suppressionButton?.state == .on { model.settings.confirmsQuit = false }
        NSApp.terminate(sender)
    }

    /// The standard About panel, with the one build number instead of "41 (41)".
    @objc func showAboutPanel(_ sender: Any?) {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationVersion: Self.version,
            .version: "",
        ])
    }

    // MARK: Dock menu

    /// Right-clicking the Dock icon: New Tab and a line per profile, the active one checked.
    public func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard let model else { return nil }
        let menu = NSMenu()
        menu.addItem(dockItem(String(localized: "New Tab"), CommandInvocation(.tabsNew)))
        menu.addItem(dockItem(String(localized: "New Window"), CommandInvocation(.windowNew)))
        menu.addItem(.separator())
        for profile in model.profiles.profiles {
            let item = dockItem(profile.name, CommandInvocation(.profilesSwitch, ["profile": .string(profile.id.uuidString)]))
            item.state = profile.id == model.profiles.activeID ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    private func dockItem(_ title: String, _ invocation: CommandInvocation) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(runDockItem(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = invocation
        return item
    }

    /// Runs a Dock menu item's command, as menu bar items do, with the window in front.
    @objc private func runDockItem(_ sender: NSMenuItem) {
        guard let invocation = sender.representedObject as? CommandInvocation else { return }
        showMainWindow()
        NSApp.activate()
        model?.perform(invocation)
    }

    /// Commands that need the app rather than the model.
    private func registerCommands(model: BrowserModel) {
        model.handle(.settingsOpen) { [weak self] invocation in
            var pane: SettingsPane?
            if let raw = invocation.string("pane") {
                guard let match = SettingsPane(rawValue: raw.lowercased()) else { throw CommandError.invalidValue("pane", raw) }
                pane = match
            }
            self?.openSettings(at: pane)
            return CommandResult()
        }
        model.handle(.agentsConnect) { [weak self] invocation in
            let raw = invocation.string("client") ?? ""
            guard let kind = AgentClientKind(rawValue: raw) else { throw CommandError.invalidValue("client", raw) }
            if kind == .chatGPT {
                guard let remote = self?.remoteAgentServer else { throw CommandError.unavailable("ChatGPT can't connect in this build.") }
                return await remote.connect(window: self?.frontController?.window)
            }
            return try await AgentConnect.connect(kind, model: model, window: self?.frontController?.window)
        }
        model.handle(.updatesCheck) { [weak self] _ in
            guard let updater = self?.updater else { throw CommandError.unavailable("Updates aren't available in this build.") }
            updater.checkForUpdates()
            return CommandResult()
        }
        model.handle(.updatesRestart) { [weak model] _ in
            guard let model, let restart = model.restartToUpdate else { throw CommandError.unavailable("No update is ready yet.") }
            model.saveNow()
            restart()
            return CommandResult()
        }
        model.handle(.updatesRollback) { [weak self, weak model] _ in
            guard let model else { throw CommandError.unavailable("Koru isn't ready yet.") }
            return try await AppRollback.goBack(model: model, window: self?.frontController?.window)
        }
        model.handle(.appReset) { [weak model] _ in
            guard let model else { throw CommandError.unavailable("Koru isn't ready yet.") }
            return try await AppResetFlow.confirmAndRestart(model: model)
        }
    }

    /// The window in front, or the first one: where the app's sheets go and what the Dock shows.
    private var frontController: BrowserWindowController? {
        windowControllers.first { $0.windowState === model?.frontWindow } ?? windowControllers.last
    }

    /// - Parameters:
    ///   - slot: the main window's number on its profile at the last quit, for its selection.
    ///   - atLaunch: the window Koru opens at launch, which plays an update's confetti.
    private func showMainWindow(slot: Int = 0, atLaunch: Bool = false) {
        guard let model else { return }
        if let front = frontController { return front.showWindow(nil) }
        let controller = BrowserWindowController(model: model, slot: slot, atLaunch: atLaunch)
        keep(controller)
        controller.showWindow(nil)
    }

    private func keep(_ controller: BrowserWindowController) {
        windowControllers.append(controller)
        controller.onClose = { [weak self] closed in
            guard let self else { return }
            windowControllers.removeAll { $0 === closed }
            // The window in front closed: the next one comes in front, even while Koru isn't active.
            if let model, model.frontWindow == nil, let next = windowControllers.last {
                next.window?.makeKeyAndOrderFront(nil)
                model.bringToFront(next.windowState)
            }
            saveWindows()
        }
        saveWindows()
    }

    /// File › New Window (⌘N) without a window open still runs `window.new`.
    @objc func newWindow(_ sender: Any?) { model?.perform(CommandInvocation(.windowNew)) }

    /// The windows Koru had at quit, behind the main one, each on its profile with its own selection.
    private func restoreWindows(_ saved: SavedWindows?, model: BrowserModel) {
        guard let saved else { return }
        let main = frontController
        for window in saved.toRestore(existing: model.profiles.profiles.map(\.id), active: model.profiles.activeID) {
            let controller = BrowserWindowController(model: model, profileID: window.profileID, frame: window.frame, slot: window.slot ?? 0, atLaunch: true)
            keep(controller)
            controller.window?.orderFront(nil)
        }
        main?.window?.makeKeyAndOrderFront(nil)
    }

    /// Writes Windows.json: the window in front first.
    private func saveWindows() {
        guard let model, let windowsStore else { return }
        let front = windowControllers.filter { $0.windowState === model.frontWindow }
        let ordered = front + windowControllers.filter { $0.windowState !== model.frontWindow }
        windowsStore.save(SavedWindows(windows: ordered.map(\.savedWindow)), with: .shared)
    }

    @objc func showSettings(_ sender: Any?) { openSettings(at: nil) }

    private func openSettings(at pane: SettingsPane?) {
        // Settings shows the profile's sites and sign-ins: not while it's locked.
        guard let model, !model.isLocked else { return }
        NSApp.activate()
        let controller = settingsController ?? SettingsWindowController(model: model)
        settingsController = controller
        controller.show(pane)
    }

    static var bundledReleaseNotes: ReleaseNotes {
        let url = Bundle.main.url(forResource: "RELEASE_NOTES", withExtension: "md")
        return ReleaseNotes(markdown: url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    /// nightly, stable or dev, from the release workflow.
    static var channel: String { Bundle.main.object(forInfoDictionaryKey: "KoruChannel") as? String ?? "dev" }

    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? ProcessInfo.processInfo.processName
    }

    static func storageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "Koru", isDirectory: true)
    }
}

/// Opening, focusing and closing windows for the model (`window.new`, a profile shown elsewhere).
extension BrowserApplication: WindowActions {
    func open(_ profile: Profile.ID) {
        guard let model else { return }
        let controller = BrowserWindowController(model: model, profileID: profile)
        if let front = frontController?.window, let window = controller.window {
            window.setFrame(front.frame, display: false)
            window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: front.frame.minX, y: front.frame.maxY)))
        }
        keep(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        // Key now, so the model shows this profile: with no tab to show, it asks what to open.
        model.bringToFront(controller.windowState)
        if model.tabs.selected == nil { model.newTab() }
    }

    func focus(_ window: WindowState) {
        windowControllers.first { $0.windowState === window }?.window?.makeKeyAndOrderFront(nil)
    }

    func close(_ window: WindowState) {
        windowControllers.first { $0.windowState === window }?.window?.close()
    }

    func window(atScreenPoint point: NSPoint) -> WindowState? {
        let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        return windowControllers.first { $0.window?.windowNumber == number }?.windowState
    }
}
