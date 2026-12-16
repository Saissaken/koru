import AppKit
import BrowserCore

/// App entry point: owns the model and the windows.
@MainActor
public final class BrowserApplication: NSObject, NSApplicationDelegate {
    private var model: BrowserModel?
    private var windowController: BrowserWindowController?
    private var settingsController: SettingsWindowController?

    public static func run() {
        let app = NSApplication.shared
        let delegate = BrowserApplication()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        var storage = Self.storageDirectory()
        #if DEBUG
        if SmokeTest.isRequested { storage = SmokeTest.storageDirectory() }
        #endif
        let model = BrowserModel(storageDirectory: storage)
        self.model = model
        NSApp.mainMenu = MainMenu.make(appName: Self.appName)
        showMainWindow()
        NSApp.activate()
        #if DEBUG
        if SmokeTest.isRequested { SmokeTest.run(model: model) }
        #endif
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
            model?.newTab()
            model?.go(to: url.absoluteString)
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
        return base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "MacBrowser", isDirectory: true)
    }
}
