import AppKit
import UniformTypeIdentifiers
import BrowserCore
import SwiftUI

/// The main window: a translucent background, the sidebar on one side
/// and the page as a rounded card filling the rest. No toolbar, no chrome.
@MainActor
public final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    public let model: BrowserModel
    let layout: BrowserLayoutView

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
        registerCommands()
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
    // Each one runs a command, so menus, the command bar and agents share one path.

    private func run(_ id: CommandID) { model.perform(CommandInvocation(id)) }

    @objc public func newTab(_ sender: Any?) { run(.tabsNew) }
    @objc public func closeTab(_ sender: Any?) {
        if !model.tabs.isEmpty {
            run(.tabsClose)
        } else if model.isPrivate {
            run(.privateClose)  // ⌘W on an empty private window leaves private browsing.
        } else {
            window?.performClose(sender)
        }
    }
    @objc public func reopenClosedTab(_ sender: Any?) { run(.tabsReopen) }
    @objc public func focusAddressBar(_ sender: Any?) { model.openCommandBar(.currentTab) }
    @objc public func toggleBrowserSidebar(_ sender: Any?) { run(.sidebarToggle) }
    @objc public func reloadPage(_ sender: Any?) { run(.pageReload) }
    @objc public func goBackPage(_ sender: Any?) { run(.pageBack) }
    @objc public func goForwardPage(_ sender: Any?) { run(.pageForward) }
    @objc public func zoomInPage(_ sender: Any?) { run(.pageZoomIn) }
    @objc public func zoomOutPage(_ sender: Any?) { run(.pageZoomOut) }
    @objc public func actualSizePage(_ sender: Any?) { run(.pageActualSize) }
    @objc public func selectNextTab(_ sender: Any?) { run(.tabsNext) }
    @objc public func selectPreviousTab(_ sender: Any?) { run(.tabsPrevious) }
    @objc public func selectTabByPosition(_ sender: NSMenuItem) { model.select(position: sender.tag) }

    @objc public func toggleFavorite(_ sender: Any?) { run(.favoritesToggle) }
    @objc public func openSplitView(_ sender: Any?) { run(.splitOpen) }
    @objc public func closeSplitView(_ sender: Any?) { run(.splitClose) }
    @objc public func swapSplitView(_ sender: Any?) { run(.splitSwap) }
    @objc public func focusOtherSplitSide(_ sender: Any?) { run(.splitFocusOther) }
    @objc public func newProfile(_ sender: Any?) { run(.profilesNew) }
    @objc public func switchProfileByPosition(_ sender: NSMenuItem) { model.switchProfile(position: sender.tag) }
    @objc public func exportProfile(_ sender: Any?) { run(.profilesExport) }
    @objc public func importProfile(_ sender: Any?) { run(.profilesImport) }
    @objc public func newPrivateWindow(_ sender: Any?) { run(.privateOpen) }

    /// Commands that need this window, for its save and open panels.
    private func registerCommands() {
        model.handle(.profilesExport) { [weak self] _ in
            try await self?.exportActiveProfile() ?? CommandResult()
        }
        model.handle(.profilesImport) { [weak self] _ in
            try await self?.importProfileFromFile() ?? CommandResult()
        }
        registerPageCommands()
    }

    private func exportActiveProfile() async throws -> CommandResult {
        guard let window, let backup = model.exportBackup(of: model.activeProfile.id) else {
            throw CommandError.unavailable("No window is open.")
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(backup.profile.name) backup.json"
        panel.message = String(localized: "Tabs and profile settings. Sign-ins and cookies stay on this Mac.")
        NSApp.activate()
        guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return CommandResult("Cancelled.") }
        do {
            try backup.encoded().write(to: url, options: .atomic)
        } catch {
            _ = await NSAlert(error: error).beginSheetModal(for: window)
            throw error
        }
        return CommandResult("Saved \(url.lastPathComponent).")
    }

    private func importProfileFromFile() async throws -> CommandResult {
        guard let window else { throw CommandError.unavailable("No window is open.") }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return CommandResult("Cancelled.") }
        do {
            let profile = try model.importBackup(Data(contentsOf: url))
            return CommandResult("Imported \(profile.name).")
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "This file isn't a profile backup")
            alert.informativeText = String(localized: "Choose a file made with Export Profile.")
            _ = await alert.beginSheetModal(for: window)
            throw CommandError.unavailable("That file isn't a profile backup.")
        }
    }

    public func windowWillClose(_ notification: Notification) {
        model.closePrivate()
        model.saveNow()
    }
}
