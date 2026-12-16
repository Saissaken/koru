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
    private var lastChannel: UpdateChannel?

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
        #if DEBUG
        if SmokeTest.isRequested { storage = SmokeTest.storageDirectory() }
        #endif
        let model = BrowserModel(storageDirectory: storage, features: features)
        self.model = model
        NSApp.mainMenu = MainMenu.make(appName: Self.appName)
        registerCommands(model: model)
        showMainWindow()
        NSApp.activate()
        #if DEBUG
        if SmokeTest.isRequested { SmokeTest.run(model: model); return }
        #endif
        startUpdater(model: model)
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
        showMainWindow()
        for url in urls {
            model?.openInNewTab(url)
        }
    }

    private func startUpdater(model: BrowserModel) {
        updater = Updater { [weak model] in model?.settings.updateChannel ?? .stable }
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

    @objc func checkForUpdates(_ sender: Any?) { model?.perform(CommandInvocation(.updatesCheck)) }

    /// Commands that need the app rather than the model.
    private func registerCommands(model: BrowserModel) {
        model.handle(.settingsOpen) { [weak self] _ in
            self?.showSettings(nil)
            return CommandResult()
        }
        model.handle(.updatesCheck) { [weak self] _ in
            guard let updater = self?.updater else { throw CommandError.unavailable("Updates aren't available in this build.") }
            updater.checkForUpdates()
            return CommandResult()
        }
    }

    private func showMainWindow() {
        guard let model else { return }
        let controller = windowController ?? BrowserWindowController(model: model)
        windowController = controller
        controller.showWindow(nil)
    }

    @objc func showSettings(_ sender: Any?) {
        guard let model else { return }
        NSApp.activate()
        let controller = settingsController ?? SettingsWindowController(model: model)
        settingsController = controller
        controller.showWindow(sender)
        controller.window?.makeKeyAndOrderFront(sender)
    }

    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? ProcessInfo.processInfo.processName
    }

    static func storageDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "Koru", isDirectory: true)
    }
}
