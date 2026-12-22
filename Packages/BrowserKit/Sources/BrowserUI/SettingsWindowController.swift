import AppKit
import BrowserCore
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    let navigation = SettingsNavigation()

    init(model: BrowserModel) {
        let controller = NSHostingController(rootView: SettingsView(model: model, navigation: navigation))
        controller.sizingOptions = []
        controller.sceneBridgingOptions = [.toolbars]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "Settings")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        // Like System Settings: no title, the sidebar runs to the top and the toolbar holds back and forward.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        // Settings windows don't go full screen.
        window.collectionBehavior.insert(.fullScreenNone)
        window.contentMinSize = NSSize(width: 640, height: 420)
        window.setContentSize(Self.defaultSize)
        window.center()
        window.setFrameUsingName("KoruSettings")
        window.setFrameAutosaveName("KoruSettings")
        super.init(window: window)
    }

    /// Fits on a 13-inch screen; the form scrolls when a pane is taller.
    private static var defaultSize: NSSize {
        let visible = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        return NSSize(width: min(780, visible.width - 80), height: min(600, visible.height - 80))
    }

    func show(_ pane: SettingsPane?) {
        if let pane {
            navigation.query = ""
            navigation.pane = pane
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
