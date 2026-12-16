import AppKit
import BrowserCore
import FeatureKit
import Observation

/// App entry point: owns the model and the windows.
@MainActor
public final class BrowserApplication: NSObject, NSApplicationDelegate {
    private var model: BrowserModel?
    private var windowController: BrowserWindowController?
    private var settingsController: SettingsWindowController?
    private var updater: Updater?
    private var agentServer: AgentServer?
    private var remoteAgentServer: RemoteAgentServer?
    private var crashReporter: CrashReporter?
    private var lastChannel: UpdateChannel?
    /// Links handed over while Koru starts: AppKit delivers them before `applicationDidFinishLaunching`.
    private var launchURLs: [URL] = []

    private let features: [any BrowserFeature]

    init(features: [any BrowserFeature]) {
        self.features = features
    }

    public static func run(features: [any BrowserFeature] = []) {
        let app = NSApplication.shared
        let delegate = BrowserApplication(features: features)
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        var storage = Self.storageDirectory()
        var downloadsFolder: URL?
        #if DEBUG
        if SmokeTest.isRequested || ExtensionCheck.isRequested {
            storage = SmokeTest.storageDirectory()
            downloadsFolder = storage.appendingPathComponent("Downloads", isDirectory: true)
        }
        #endif
        let model = BrowserModel(storageDirectory: storage, features: features, downloadsFolder: downloadsFolder)
        self.model = model
        #if DEBUG
        // Test and benchmark runs start from a clean install, but not in the welcome tour.
        if SmokeTest.isRequested && !UXScreenshots.isRequested { model.settings.hasCompletedOnboarding = true }
        #endif
        remoteAgentServer = RemoteAgentServer(model: model)
        NSApp.mainMenu = MainMenu.make(appName: Self.appName)
        MainMenu.apply(model.shortcuts, to: NSApp.mainMenu)
        model.shortcutsDidChange = { MainMenu.apply($0, to: NSApp.mainMenu) }
        registerCommands(model: model)
        let crashReporter = CrashReporter(directory: storage)
        crashReporter.registerCommands(on: model)
        self.crashReporter = crashReporter
        model.loadReleaseNotes(Self.bundledReleaseNotes, version: Self.version, channel: Self.channel)
        showMainWindow()
        for url in launchURLs { model.openInNewTab(url) }
        launchURLs = []
        NSApp.activate()
        let agentServer = AgentServer(model: model)
        self.agentServer = agentServer
        #if DEBUG
        if PerformanceRun.isRequested { PerformanceRun.run(model: model); return }
        if ExtensionCheck.isRequested { ExtensionCheck.run(model: model); return }
        if Walkthrough.isRequested { Walkthrough.run(model: model); return }
        if UXScreenshots.isRequested { UXScreenshots.run(model: model); return }
        if SmokeTest.isRequested { SmokeTest.run(model: model, agentServer: agentServer); return }
        #endif
        startUpdater(model: model)
        model.offerImport()
        agentServer.update()
        observeAgentAccess(model: model)
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showMainWindow() }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        model?.saveNow()
    }

    public func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// Opens links when the app is the default browser or another app hands one over.
    public func application(_ application: NSApplication, open urls: [URL]) {
        guard model != nil else { launchURLs += urls; return }
        showMainWindow()
        for url in urls {
            model?.openInNewTab(url)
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
            _ = model.agentAccess
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                agentServer?.dropClients(notIn: model.agentAccess)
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
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }
        if alert.suppressionButton?.state == .on { model.settings.confirmsQuit = false }
        NSApp.terminate(sender)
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
                return await remote.connect(window: self?.windowController?.window)
            }
            return try await AgentConnect.connect(kind, model: model, window: self?.windowController?.window)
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
    }

    private func showMainWindow() {
        guard let model else { return }
        let controller = windowController ?? BrowserWindowController(model: model)
        windowController = controller
        controller.showWindow(nil)
    }

    @objc func showSettings(_ sender: Any?) { openSettings(at: nil) }

    private func openSettings(at pane: SettingsPane?) {
        guard let model else { return }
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
