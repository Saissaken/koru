import AppKit
import UniformTypeIdentifiers
import BrowserCore
import SwiftUI
import WebEngine

/// The main window: a translucent background, the sidebar on one side
/// and the page as a rounded card filling the rest. No toolbar, no chrome.
@MainActor
public final class BrowserWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    public let model: BrowserModel
    /// What this window shows (AR-08): the model keeps what windows share.
    let windowState: WindowState
    let layout: BrowserLayoutView
    let chrome = WindowChrome()
    /// Where AppKit puts each window button, before we move them into a sidebar on the other side:
    /// its distance from the side of the window the buttons start on.
    private var defaultButtonOffsets: [CGFloat] = []
    private var buttonObservers: [NSObjectProtocol] = []
    private var keyMonitor: Any?

    /// Called when the window closes, so the app lets it go.
    var onClose: ((BrowserWindowController) -> Void)?

    /// - Parameters:
    ///   - profileID: the profile a window opened with `window.new` shows. Nil: the main window,
    ///     on the active profile, which keeps its place on screen between launches.
    ///   - frame: where a restored window was (`NSStringFromRect`).
    ///   - slot: a restored window's number on its profile, whose selected tab it shows again.
    ///   - atLaunch: one of the windows Koru opens at launch, which play an update's confetti.
    public init(model: BrowserModel, profileID: Profile.ID? = nil, frame: String? = nil, slot: Int = 0, atLaunch: Bool = false) {
        self.model = model
        let windowState = WindowState(profileID: profileID ?? model.profiles.activeID, slot: slot)
        self.windowState = windowState
        model.addWindow(windowState)
        layout = BrowserLayoutView(model: model, chrome: chrome, windowState: windowState, playsLaunchConfetti: atLaunch)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // Only the sidebar's top row drags the window, so dragging tabs or text never moves it.
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(width: 520, height: 360)
        window.tabbingMode = .disallowed
        window.contentView = layout
        // The app lets go of a closed window; AppKit must not release it a second time.
        window.isReleasedWhenClosed = false
        if profileID == nil {
            window.setFrameAutosaveName("BrowserWindow")
            if !window.setFrameUsingName("BrowserWindow") { window.center() }
        } else if let frame {
            window.setFrame(NSRectFromString(frame), display: false)
        }

        super.init(window: window)
        window.delegate = self
        model.undoManager = window.undoManager
        layout.onChromeChange = { [weak self] in self?.updateWindowButtons() }
        observeWindowButtons()
        updateWindowButtons()
        registerCommands()
        listenForShortcuts()
        guard profileID == nil else { return }
        if !model.settings.hasCompletedOnboarding {
            model.showOnboarding()
        } else if model.tabs.isEmpty {
            model.newTab()
        }
    }

    /// Runs the command a key press is bound to, before the page or a field sees the key.
    /// Menus show the same keys; this also covers commands without a menu item and extra keys.
    private func listenForShortcuts() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let handled = MainActor.assumeIsolated { self?.handleKeyEvent(event) ?? false }
            return handled ? nil : event
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        if event.type == .flagsChanged {
            endRecentSwitchIfReleased(event.modifierFlags)
            return false
        }
        if recentSwitchModifiers != nil, event.keyCode == 53 {
            recentSwitchModifiers = nil
            model.endRecentSwitch(commit: false)
            return true
        }
        return runShortcut(for: event) || runFeatureKey(for: event)
    }

    /// Keys a feature takes after Koru's own shortcuts, like a Chrome extension's (`commands` in its manifest).
    private func runFeatureKey(for event: NSEvent) -> Bool {
        guard let window, event.window === window, window.attachedSheet == nil, model.onboarding == nil else { return false }
        for feature in model.enabledFeatures {
            if let invocation = feature.invocation(forKey: event) {
                model.perform(invocation)
                return true
            }
        }
        return false
    }

    /// The modifiers of the ⌃Tab press that started a switch; letting go of them switches tabs.
    private var recentSwitchModifiers: NSEvent.ModifierFlags?

    private func endRecentSwitchIfReleased(_ flags: NSEvent.ModifierFlags) {
        guard let held = recentSwitchModifiers, !flags.contains(held) else { return }
        recentSwitchModifiers = nil
        model.endRecentSwitch()
    }

    private func runShortcut(for event: NSEvent) -> Bool {
        // The welcome tour takes Return and Escape itself; no command runs behind it.
        guard let window, event.window === window, window.attachedSheet == nil, model.onboarding == nil,
              let chord = KeyChord(event: event), let shortcut = model.shortcuts.invocation(for: chord)
        else { return false }
        let invocation = shortcut.forArrowKeys(in: layout.readingDirection)
        if invocation.id == .tabsRecentNext || invocation.id == .tabsRecentPrevious {
            // Like ⌘Tab: while the modifiers stay down, more presses walk the list.
            let held = event.modifierFlags.intersection([.control, .option, .command])
            if !held.isEmpty {
                recentSwitchModifiers = held
                model.beginRecentSwitch()
            }
        }
        if invocation.id == .tabsClose, model.tabs.isEmpty {
            closeTab(nil)  // An empty window closes; an empty private window leaves private browsing.
        } else {
            model.perform(invocation)
        }
        return true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var windowButtons: [NSButton] {
        [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window?.standardWindowButton($0) }
    }

    /// AppKit lays the buttons out again on resize and on activation; put them back each time.
    private func observeWindowButtons() {
        for button in windowButtons {
            button.postsFrameChangedNotifications = true
            buttonObservers.append(NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: button, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateWindowButtons() }
            })
        }
    }

    /// The window buttons live in the sidebar's top row, on whichever side the sidebar is.
    /// With the sidebar hidden the page goes edge to edge, so they hide too.
    private func updateWindowButtons() {
        guard let window else { return }
        let buttons = windowButtons
        let fullScreen = window.styleMask.contains(.fullScreen)
        let width = window.frame.width
        // They start on the left, or on the right when a right-to-left language mirrors the title bar.
        let buttonsOnLeft = window.windowTitlebarLayoutDirection != .rightToLeft
        if defaultButtonOffsets.count != buttons.count {
            defaultButtonOffsets = buttons.map { buttonsOnLeft ? $0.frame.minX : width - $0.frame.minX }
        }
        let sidebarOnLeft = layout.sidebarSide == .left
        let sidebarWidth = layout.sidebarWidth
        let travel = width - sidebarWidth
        let shift: CGFloat = fullScreen || buttonsOnLeft == sidebarOnLeft ? 0 : (buttonsOnLeft ? travel : -travel)
        for (button, offset) in zip(buttons, defaultButtonOffsets) {
            let x = (buttonsOnLeft ? offset : width - offset) + shift
            button.isHidden = !(model.settings.isSidebarVisible || chrome.isSidebarPeeking)
            if abs(button.frame.minX - x) > 0.5 { button.setFrameOrigin(NSPoint(x: x, y: button.frame.minY)) }
        }
        if chrome.isFullScreen != fullScreen { chrome.isFullScreen = fullScreen }
        guard !fullScreen, let zoom = buttons.last else { return }
        let frames = buttons.map { $0.convert($0.bounds, to: nil) }
        let midY = (window.frame.height - zoom.convert(zoom.bounds, to: nil).midY).rounded()
        // How far the buttons reach into the sidebar from the edge they sit at, where its top row starts.
        let sidebarMinX = sidebarOnLeft ? 0 : travel
        let trailing = (buttonsOnLeft
            ? frames.reduce(0) { max($0, $1.maxX) } - sidebarMinX
            : sidebarMinX + sidebarWidth - frames.reduce(width) { min($0, $1.minX) }).rounded()
        if chrome.buttonsMidY != midY { chrome.buttonsMidY = midY }
        if chrome.buttonsTrailing != trailing { chrome.buttonsTrailing = trailing }
    }

    /// Shows or hides the sidebar over the page, as the pointer at the edge does. For the smoke test.
    func setSidebarPeeking(_ peeking: Bool) { layout.setSidebarPeeking(peeking) }

    /// Whether swipes are on for the page in front. For the smoke test.
    var swipesOnFocusedPage: Bool? { layout.swipesOnFocusedPage }

    /// Where the close button sits, in window coordinates. For the smoke test.
    var closeButtonFrame: NSRect? { windowButtons.first.map { $0.convert($0.bounds, to: nil) } }

    public func windowDidResize(_ notification: Notification) { updateWindowButtons() }
    public func windowDidEnterFullScreen(_ notification: Notification) { updateWindowButtons() }
    public func windowDidExitFullScreen(_ notification: Notification) { updateWindowButtons() }
    /// The window in front owns the commands that show its sheets and panels, and its undo stack.
    public func windowDidBecomeKey(_ notification: Notification) {
        model.bringToFront(windowState)
        model.undoManager = window?.undoManager
        registerCommands()
        updateWindowButtons()
    }
    public func windowDidResignKey(_ notification: Notification) {
        guard recentSwitchModifiers != nil else { return }
        recentSwitchModifiers = nil
        model.endRecentSwitch()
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
    @objc public func pasteAndGo(_ sender: Any?) { run(.tabsPasteAndGo) }
    @objc public func fillFromContacts(_ sender: Any?) { run(.autofillFromContacts) }
    @objc public func focusAddressBar(_ sender: Any?) { run(.tabsEditAddress) }
    @objc public func toggleBrowserSidebar(_ sender: Any?) { run(.sidebarToggle) }
    @objc public func reloadPage(_ sender: Any?) { run(.pageReload) }
    // Not `stopLoading(_:)`: the web view answers that one itself, without the command.
    @objc public func stopLoadingPage(_ sender: Any?) { run(.pageStop) }
    @objc public func showSiteInformation(_ sender: Any?) { run(.siteInfo) }
    @objc public func toggleReaderMode(_ sender: Any?) { run(.readerToggle) }
    @objc public func togglePictureInPicture(_ sender: Any?) { run(.mediaPictureInPicture) }
    @objc public func speedUpVideo(_ sender: Any?) { run(.mediaSpeedUp) }
    @objc public func slowDownVideo(_ sender: Any?) { run(.mediaSlowDown) }
    @objc public func resetVideoSpeed(_ sender: Any?) { run(.mediaResetSpeed) }
    @objc public func goBackPage(_ sender: Any?) { run(.pageBack) }
    @objc public func goForwardPage(_ sender: Any?) { run(.pageForward) }
    @objc public func zoomInPage(_ sender: Any?) { run(.pageZoomIn) }
    @objc public func zoomOutPage(_ sender: Any?) { run(.pageZoomOut) }
    @objc public func actualSizePage(_ sender: Any?) { run(.pageActualSize) }
    @objc public func toggleDarkModeForSite(_ sender: Any?) { run(.darkPagesToggleForSite) }
    /// The page takes the keys first, so Esc and ↑ reach the picker even from the address field.
    @objc public func hideElement(_ sender: Any?) {
        if let webView = model.selectedPage?.webView { window?.makeFirstResponder(webView) }
        run(.pageHideElement)
    }
    @objc public func selectNextTab(_ sender: Any?) { run(.tabsNext) }
    @objc public func selectPreviousTab(_ sender: Any?) { run(.tabsPrevious) }
    @objc public func selectRecentTab(_ sender: Any?) { run(.tabsRecentNext) }
    @objc public func selectRecentTabReversed(_ sender: Any?) { run(.tabsRecentPrevious) }
    @objc public func selectTabByPosition(_ sender: NSMenuItem) {
        model.perform(CommandInvocation(.tabsSelectPosition, ["position": .integer(sender.tag + 1)]))
    }

    @objc public func toggleFavorite(_ sender: Any?) { run(.favoritesToggle) }
    @objc public func copyLink(_ sender: Any?) { run(.tabsCopyLink) }

    /// Asks first, like Safari, with how much to clear. The command itself (agents, CLI) doesn't ask.
    @objc public func clearHistory(_ sender: Any?) { model.confirmThenPerform(CommandInvocation(.historyClear), in: window) }
    @objc public func openSplitView(_ sender: Any?) { run(.splitOpen) }
    @objc public func addToSplitView(_ sender: Any?) { run(.splitAdd) }
    @objc public func showDownloads(_ sender: Any?) { run(.downloadsShow) }
    @objc public func showLibrary(_ sender: Any?) { run(.libraryShow) }
    @objc public func showTaskManager(_ sender: Any?) { run(.tabsTaskManager) }
    @objc public func takeScreenshot(_ sender: Any?) { run(.screenshotCapture) }
    @objc public func copyFullPageScreenshot(_ sender: Any?) { run(.screenshotCopyPage) }
    @objc public func closeSplitView(_ sender: Any?) { run(.splitClose) }
    @objc public func swapSplitView(_ sender: Any?) { run(.splitSwap) }
    @objc public func focusOtherSplitSide(_ sender: Any?) { run(.splitFocusOther) }
    @objc public func newProfile(_ sender: Any?) { run(.profilesNew) }
    @objc public func nextProfile(_ sender: Any?) { run(.profilesNext) }
    @objc public func previousProfile(_ sender: Any?) { run(.profilesPrevious) }
    @objc public func switchProfileByPosition(_ sender: NSMenuItem) {
        model.perform(CommandInvocation(.profilesSwitchPosition, ["position": .integer(sender.tag + 1)]))
    }
    @objc public func exportProfile(_ sender: Any?) { run(.profilesExport) }
    @objc public func importProfile(_ sender: Any?) { run(.profilesImport) }
    @objc public func newPrivateWindow(_ sender: Any?) { run(.privateOpen) }
    @objc public func sendFeedback(_ sender: Any?) { run(.appFeedback) }
    @objc public func showReleaseNotes(_ sender: Any?) { run(.appWhatsNew) }

    // MARK: Menu validation

    /// Menus show only what can run now: decided in `MenuItemState`, from a snapshot of the model.
    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let invocation = menuItem.representedObject as? CommandInvocation else { return true }
        let state = MenuItemState.state(for: invocation, in: menuContext)
        switch state.title {
        case .english(let text): menuItem.title = String(localized: String.LocalizationValue(text))
        case .name(let name): menuItem.title = name
        case nil: break
        }
        if [.profilesSwitchPosition, .devDisableCaches, .devResponsive].contains(invocation.id) { menuItem.state = state.isChecked ? .on : .off }
        return state.isEnabled
    }

    private var menuContext: MenuContext {
        let page = model.tabs.selectedID.flatMap(model.state(of:))
        let profiles = model.profiles
        return MenuContext(
            canGoBack: page?.canGoBack == true,
            canGoForward: page?.canGoForward == true,
            isLoading: page?.isLoading == true,
            isSplitOpen: model.tabs.split != nil,
            isSplitOnScreen: model.tabs.visibleSplit != nil,
            tabCount: model.tabs.tabs.count,
            profileNames: profiles.profiles.map(\.name),
            activeProfileIndex: profiles.profiles.firstIndex { $0.id == profiles.activeID },
            isSidebarVisible: model.settings.isSidebarVisible,
            areCachesDisabled: model.areCachesDisabled,
            isResponsive: model.tabs.selectedID.map { model.responsiveViewports[$0] != nil } ?? false
        )
    }

    /// Commands that need this window, for its save and open panels.
    private func registerCommands() {
        model.handle(.profilesExport) { [weak self] _ in
            try await self?.exportActiveProfile() ?? CommandResult()
        }
        model.handle(.profilesImport) { [weak self] _ in
            try await self?.importProfileFromFile() ?? CommandResult()
        }
        registerPageCommands()
        registerSpellingCommands()
        model.handle(.appFeedback, inContext: { [weak self] invocation, context in
            guard let self else { return CommandResult() }
            // Agents get the filled-in address to hand to the person; nothing opens on screen (AR-02).
            if let feedback = try model.feedback(from: invocation) {
                if !context.isAgent { model.send(feedback) }
                return try .json(FeedbackInfo(feedback))
            }
            guard !context.isAgent else { throw CommandError.missingArgument("text") }
            let kind = try model.feedbackKind(invocation)
            showFeedbackSheet(kind: kind)
            return CommandResult()
        })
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
        if windowState.isPrivate { model.closePrivate() }
        model.saveNow()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        model.removeWindow(windowState)
        onClose?(self)
    }

    /// Where the window is, for Windows.json.
    var savedWindow: SavedWindows.Window {
        SavedWindows.Window(profileID: model.isFront(windowState) ? model.profiles.activeID : windowState.profileID,
                            frame: window.map { NSStringFromRect($0.frame) }, slot: windowState.slot)
    }
}
