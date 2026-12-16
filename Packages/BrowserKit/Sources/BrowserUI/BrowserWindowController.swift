import AppKit
import BrowserCore
import SwiftUI

/// The main window: a translucent background, the sidebar on one side
/// and the page as a rounded card filling the rest. No toolbar, no chrome.
@MainActor
public final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    public let model: BrowserModel
    private let layout: BrowserLayoutView

    public init(model: BrowserModel) {
        self.model = model
        layout = BrowserLayoutView(model: model)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 520, height: 360)
        window.tabbingMode = .disallowed
        window.contentView = layout
        window.setFrameAutosaveName("BrowserWindow")
        if !window.setFrameUsingName("BrowserWindow") { window.center() }

        super.init(window: window)
        window.delegate = self
        layout.onChromeChange = { [weak self] in self?.updateWindowButtons() }
        updateWindowButtons()
        if model.tabs.isEmpty { model.newTab() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Traffic lights live in the sidebar. With the sidebar hidden the page goes edge to edge, so they hide too.
    private func updateWindowButtons() {
        let show = model.settings.isSidebarVisible || model.settings.sidebarPosition == .trailing
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window?.standardWindowButton(kind)?.isHidden = !show
        }
    }

    // MARK: Actions (reached through the responder chain from the main menu)

    @objc public func newTab(_ sender: Any?) { model.newTab() }
    @objc public func closeTab(_ sender: Any?) {
        if model.tabs.isEmpty { window?.performClose(sender) } else { model.closeSelected() }
    }
    @objc public func reopenClosedTab(_ sender: Any?) { model.reopenClosedTab() }
    @objc public func focusAddressBar(_ sender: Any?) { model.openCommandBar(.currentTab) }
    @objc public func toggleBrowserSidebar(_ sender: Any?) {
        model.settings.isSidebarVisible.toggle()
    }
    @objc public func reloadPage(_ sender: Any?) { model.selectedPage?.reload() }
    @objc public func goBackPage(_ sender: Any?) { model.selectedPage?.goBack() }
    @objc public func goForwardPage(_ sender: Any?) { model.selectedPage?.goForward() }
    @objc public func zoomInPage(_ sender: Any?) { model.selectedPage?.zoom(by: 0.1) }
    @objc public func zoomOutPage(_ sender: Any?) { model.selectedPage?.zoom(by: -0.1) }
    @objc public func actualSizePage(_ sender: Any?) { model.selectedPage?.resetZoom() }
    @objc public func selectNextTab(_ sender: Any?) { model.selectAdjacent(1) }
    @objc public func selectPreviousTab(_ sender: Any?) { model.selectAdjacent(-1) }
    @objc public func selectTabByPosition(_ sender: NSMenuItem) { model.select(position: sender.tag) }

    public func windowWillClose(_ notification: Notification) {
        model.saveNow()
    }
}
