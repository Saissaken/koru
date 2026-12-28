import AppKit
import BrowserCore
import FeatureKit
import Foundation
import WebKit

/// One profile's extensions: a `WKWebExtensionController` of its own, so what extensions store
/// (chrome.storage, their pages' data) stays in that profile, with that profile's sign-ins.
@MainActor
final class ExtensionProfile: NSObject {
    let profileID: Profile.ID
    let controller: WKWebExtensionController
    private weak var host: (any FeatureHost)?
    private(set) var contexts: [String: WKWebExtensionContext] = [:]
    /// Why an extension didn't load, by id, for Settings and extensions.list.
    private(set) var loadErrors: [String: String] = [:]
    /// What WebKit noted about an extension it still loaded, like a key it doesn't support.
    private(set) var loadWarnings: [String: [String]] = [:]
    private var tabs: [UUID: ExtensionTab] = [:]
    private var selected: UUID?
    private var told: [UUID: Told] = [:]
    private(set) lazy var window = ExtensionWindow(profile: self)
    private var windowOpened = false
    /// Optional permissions and sites you allowed before, by extension id, and where to keep new answers.
    private let remembered: (String) -> ExtensionGrants
    private let remember: (String, ExtensionGrants) -> Void
    /// Which sites each extension may reach, as you chose in Settings.
    private let siteAccess: (String) -> ExtensionSiteAccess
    /// Sites granted because of your site access choice, by extension id: not remembered as allowed.
    private var chosenSites: [String: Set<WKWebExtension.MatchPattern>] = [:]
    /// Watches each running extension's permissions, to remember what you allow or it gives back.
    private var permissionObservers: [String: [any NSObjectProtocol]] = [:]

    /// What extensions were last told about a tab, to tell them only what changed.
    private struct Told: Equatable {
        var url: URL?
        var title: String
        var isLoading: Bool
    }

    /// - Parameter store: the profile's website data store, the same object its pages use.
    init(profileID: Profile.ID, store: WKWebsiteDataStore, host: any FeatureHost,
         remembered: @escaping (String) -> ExtensionGrants, remember: @escaping (String, ExtensionGrants) -> Void,
         siteAccess: @escaping (String) -> ExtensionSiteAccess) {
        self.profileID = profileID
        self.host = host
        self.remembered = remembered
        self.remember = remember
        self.siteAccess = siteAccess
        let configuration = WKWebExtensionController.Configuration(identifier: profileID)
        configuration.defaultWebsiteDataStore = store
        configuration.webViewConfiguration.websiteDataStore = store
        controller = WKWebExtensionController(configuration: configuration)
        super.init()
        controller.delegate = self
    }

    // MARK: Loading

    func isLoaded(_ id: String) -> Bool { contexts[id] != nil }

    func load(_ installed: InstalledExtension, from folder: URL) async {
        guard contexts[installed.id] == nil else { return }
        do {
            let webExtension = try await WKWebExtension(resourceBaseURL: folder)
            // Loaded meanwhile by another call.
            guard contexts[installed.id] == nil else { return }
            let context = WKWebExtensionContext(for: webExtension)
            // The same id every launch, so what it stored is found again.
            context.uniqueIdentifier = installed.id
            if let base = URL(string: "webkit-extension://\(installed.id)/") { context.baseURL = base }
            // You approved what it asks for when you installed it. What it may ask for later
            // (optional permissions) waits for you to allow it when it asks.
            let permissions = webExtension.requestedPermissions.subtracting(webExtension.optionalPermissions)
            let patterns = webExtension.allRequestedMatchPatterns.subtracting(webExtension.optionalPermissionMatchPatterns)
            for permission in permissions { context.setPermissionStatus(.grantedExplicitly, for: permission) }
            grantSites(patterns, to: installed.id, in: context)
            restoreGrants(of: installed.id, in: context)
            #if DEBUG
            context.isInspectable = true
            #endif
            try controller.load(context)
            contexts[installed.id] = context
            observePermissions(of: installed.id, in: context)
            loadErrors[installed.id] = nil
            loadWarnings[installed.id] = webExtension.errors.map(\.localizedDescription)
            if !windowOpened {
                windowOpened = true
                controller.didOpenWindow(window)
                controller.didFocusWindow(window)
            }
        } catch {
            loadErrors[installed.id] = error.localizedDescription
        }
    }

    func unload(_ id: String) {
        guard let context = contexts.removeValue(forKey: id) else { return }
        for observer in permissionObservers.removeValue(forKey: id) ?? [] { NotificationCenter.default.removeObserver(observer) }
        chosenSites[id] = nil
        try? controller.unload(context)
    }

    // MARK: Site access

    /// The sites it asked for, as far as your site access choice lets it: all of them, none until you
    /// use it (on click), or only the sites you listed, where it asked for them.
    private func grantSites(_ requested: Set<WKWebExtension.MatchPattern>, to id: String, in context: WKWebExtensionContext) {
        switch siteAccess(id) {
        case .allSites:
            for pattern in requested { context.setPermissionStatus(.grantedExplicitly, for: pattern) }
        case .onClick:
            break
        case .sites(let hosts):
            var chosen: Set<WKWebExtension.MatchPattern> = []
            for host in hosts {
                // The site and its www. name, as pages to check against what it asked for. Nothing is fetched.
                let urls = [host, "www." + host].compactMap { name -> URL? in
                    var page = URLComponents()
                    page.scheme = "https"
                    page.host = name
                    page.path = "/"
                    return page.url
                }
                guard urls.contains(where: { url in requested.contains { $0.matches(url) } }),
                      let pattern = try? WKWebExtension.MatchPattern(string: "*://*.\(host)/*") else { continue }
                context.setPermissionStatus(.grantedExplicitly, for: pattern)
                chosen.insert(pattern)
            }
            chosenSites[id] = chosen
        }
    }

    /// Using an extension that runs on click opens the page's site to it for a while, if it asked for that site.
    private func grantOnClick(_ id: String, in context: WKWebExtensionContext) {
        guard siteAccess(id) == .onClick, let url = activeTab?.page.url else { return }
        let requested = context.webExtension.allRequestedMatchPatterns
        guard requested.contains(where: { $0.matches(url) }) else { return }
        context.setPermissionStatus(.grantedExplicitly, for: url, expirationDate: Date().addingTimeInterval(ExtensionSiteAccess.onClickDuration))
    }

    // MARK: Optional permissions you allowed

    /// What you allowed it before, so you aren't asked again after Koru restarts. Only what its manifest
    /// lets it ask for; sites were checked against it when you allowed them.
    private func restoreGrants(of id: String, in context: WKWebExtensionContext) {
        let grants = remembered(id)
        let optional = context.webExtension.optionalPermissions
        for name in grants.permissions {
            let permission = WKWebExtension.Permission(rawValue: name)
            if optional.contains(permission) { context.setPermissionStatus(.grantedExplicitly, for: permission) }
        }
        for site in grants.sites {
            if let pattern = try? WKWebExtension.MatchPattern(string: site) { context.setPermissionStatus(.grantedExplicitly, for: pattern) }
        }
    }

    private func observePermissions(of id: String, in context: WKWebExtensionContext) {
        let names: [Notification.Name] = [
            WKWebExtensionContext.permissionsWereGrantedNotification,
            WKWebExtensionContext.grantedPermissionsWereRemovedNotification,
            WKWebExtensionContext.permissionMatchPatternsWereGrantedNotification,
            WKWebExtensionContext.grantedPermissionMatchPatternsWereRemovedNotification,
        ]
        permissionObservers[id] = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: context, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.rememberGrants(of: id) }
            }
        }
    }

    /// Keeps what it holds beyond what it got at install, if it lasts: not a grant for one tab or a while.
    private func rememberGrants(of id: String) {
        guard let context = contexts[id] else { return }
        let webExtension = context.webExtension
        let required = webExtension.allRequestedMatchPatterns.subtracting(webExtension.optionalPermissionMatchPatterns)
        let lasting = Date().addingTimeInterval(24 * 60 * 60)
        let permissions = context.grantedPermissions.filter { webExtension.optionalPermissions.contains($0.key) && $0.value > lasting }
        let chosen = chosenSites[id] ?? []
        let sites = context.grantedPermissionMatchPatterns.filter { !required.contains($0.key) && !chosen.contains($0.key) && $0.value > lasting }
        remember(id, ExtensionGrants(permissions: permissions.keys.map(\.rawValue), sites: sites.keys.map(\.string)))
    }

    /// Deletes what an extension stored in this profile.
    func removeData(of id: String) {
        let types = WKWebExtensionController.allExtensionDataTypes
        controller.fetchDataRecords(ofTypes: types) { [weak self] records in
            let mine = records.filter { $0.uniqueIdentifier == id }
            guard !mine.isEmpty else { return }
            self?.controller.removeData(ofTypes: types, from: mine) {}
        }
    }

    // MARK: Actions

    /// Runs an extension's toolbar action on the tab on screen: its popup, or what it does on a click.
    func performAction(_ id: String) throws {
        guard let context = contexts[id] else { throw CommandError.unavailable("That extension isn't running.") }
        let tab = selected.flatMap { tabs[$0] }
        grantOnClick(id, in: context)
        context.performAction(for: tab)
    }

    func optionsPage(of id: String) -> URL? { contexts[id]?.optionsPageURL }

    /// Runs one of an extension's own commands (`commands` in its manifest) on the tab on screen.
    func performCommand(_ commandID: String, of id: String) throws {
        guard let context = contexts[id] else { throw CommandError.unavailable("That extension isn't running.") }
        guard let command = context.commands.first(where: { $0.id == commandID }) else {
            throw CommandError.unavailable("That extension has no command \(commandID).")
        }
        grantOnClick(id, in: context)
        context.performCommand(command)
    }

    /// The extension command a key press is the shortcut of, if any. Never a key macOS or a menu
    /// keeps (⌘C, ⌘Q…): those stay theirs, and the command still runs from ⌘T (EXT2-1).
    func command(for event: NSEvent) -> ExtensionCommandName? {
        for (id, context) in contexts {
            if let command = context.command(for: event), !Self.isReserved(command) {
                return ExtensionCommandName(extension: id, command: command.id)
            }
        }
        return nil
    }

    private static let shortcutModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    /// A command's shortcut, as Koru writes chords. Nil without one.
    static func chord(of command: WKWebExtension.Command) -> KeyChord? {
        guard let key = command.activationKey, !key.isEmpty else { return nil }
        var modifiers: KeyChord.Modifiers = []
        let flags = command.modifierFlags
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return KeyChord(key, modifiers)
    }

    /// Whether a command's shortcut is a key macOS, every Mac app or one of Koru's menus keeps.
    static func isReserved(_ command: WKWebExtension.Command) -> Bool {
        guard let chord = chord(of: command), let key = command.activationKey?.lowercased() else { return true }
        let flags = command.modifierFlags.intersection(shortcutModifiers)
        return ExtensionShortcuts.isReserved(chord) || NSApp.mainMenu.map { menuHasKey($0, key, flags) } == true
    }

    /// Whether a menu item, in `menu` or below, has this key and these modifiers.
    private static func menuHasKey(_ menu: NSMenu, _ key: String, _ flags: NSEvent.ModifierFlags) -> Bool {
        menu.items.contains { item in
            if let submenu = item.submenu, menuHasKey(submenu, key, flags) { return true }
            let equivalent = item.keyEquivalent
            guard !equivalent.isEmpty else { return false }
            var mask = item.keyEquivalentModifierMask.intersection(shortcutModifiers)
            // An upper-case key equivalent means ⇧.
            if equivalent != equivalent.lowercased() { mask.insert(.shift) }
            return equivalent.lowercased() == key && mask == flags
        }
    }

    // MARK: Tabs

    /// Brings what extensions know of the profile's tabs up to date.
    func sync() {
        guard let host else { return }
        let pages = host.pages(in: profileID)
        let ids = Set(pages.map(\.id))
        for (id, tab) in tabs where !ids.contains(id) {
            controller.didCloseTab(tab, windowIsClosing: false)
            tabs[id] = nil
            told[id] = nil
        }
        for page in pages {
            let now = Told(url: page.url, title: page.title, isLoading: page.isLoading)
            if let tab = tabs[page.id] {
                tab.page = page
                if let before = told[page.id], before != now {
                    var changed: WKWebExtension.TabChangedProperties = []
                    if before.url != now.url { changed.insert(.URL) }
                    if before.title != now.title { changed.insert(.title) }
                    if before.isLoading != now.isLoading { changed.insert(.loading) }
                    controller.didChangeTabProperties(changed, for: tab)
                }
            } else {
                let tab = ExtensionTab(page: page, profile: self)
                tabs[page.id] = tab
                controller.didOpenTab(tab)
            }
            told[page.id] = now
        }
        let selectedNow = pages.first(where: \.isSelected)?.id
        if selectedNow != selected, let id = selectedNow, let tab = tabs[id] {
            controller.didActivateTab(tab, previousActiveTab: selected.flatMap { tabs[$0] })
        }
        selected = selectedNow
    }

    /// The profile's tabs in sidebar order.
    var orderedTabs: [ExtensionTab] {
        (host?.pages(in: profileID) ?? []).compactMap { tabs[$0.id] }
    }

    var activeTab: ExtensionTab? { selected.flatMap { tabs[$0] } }

    func index(of tab: ExtensionTab) -> Int { orderedTabs.firstIndex { $0 === tab } ?? 0 }

    var isOnScreen: Bool { host?.activeProfileID == profileID }

    func select(_ tab: ExtensionTab) { host?.selectTab(tab.page.id) }
    func close(_ tab: ExtensionTab) { host?.closeTab(tab.page.id) }
    func load(_ url: URL, in tab: ExtensionTab) { host?.load(url, inTab: tab.page.id) }
    func wake(_ tab: ExtensionTab) -> WKWebView? { tab.page.webView ?? host?.wake(tab.page.id) }

    /// Opens a tab for an extension and returns it, told to extensions first so they know it.
    func openTab(_ url: URL, selected: Bool) -> ExtensionTab? {
        guard let page = host?.openTab(url, in: profileID, selected: selected) else { return nil }
        sync()
        return tabs[page.id]
    }

    /// The web view to show a popup from: the page on screen.
    var anchorView: NSView? {
        guard isOnScreen, let page = host?.pages(in: profileID).first(where: \.isSelected) else { return nil }
        return page.webView?.window == nil ? nil : page.webView
    }
}

// MARK: - What extensions ask of the browser

extension ExtensionProfile: WKWebExtensionControllerDelegate {
    func webExtensionController(_ controller: WKWebExtensionController, openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [window]
    }

    func webExtensionController(_ controller: WKWebExtensionController, focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        isOnScreen ? window : nil
    }

    func webExtensionController(_ controller: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for extensionContext: WKWebExtensionContext, completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        guard let url = configuration.url ?? URL(string: "about:blank"), ExtensionNavigation.allows(url),
              let tab = openTab(url, selected: configuration.shouldBeActive) else {
            completionHandler(nil, ExtensionsError.noTab)
            return
        }
        completionHandler(tab, nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController, openOptionsPageFor extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        guard let url = extensionContext.optionsPageURL else { completionHandler(nil); return }
        _ = openTab(url, selected: true)
        completionHandler(nil)
    }

    /// More than it got at install: you're asked, and only what it declared can be allowed.
    func webExtensionController(_ controller: WKWebExtensionController, promptForPermissions permissions: Set<WKWebExtension.Permission>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void) {
        let declared = extensionContext.webExtension.requestedPermissions.union(extensionContext.webExtension.optionalPermissions)
        let asked = permissions.intersection(declared)
        ask(extensionContext, for: asked.map(\.rawValue)) { completionHandler($0 ? asked : [], nil) }
    }

    func webExtensionController(_ controller: WKWebExtensionController, promptForPermissionToAccess urls: Set<URL>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<URL>, Date?) -> Void) {
        let declared = extensionContext.webExtension.allRequestedMatchPatterns.union(extensionContext.webExtension.optionalPermissionMatchPatterns)
        let asked = urls.filter { url in declared.contains { $0.matches(url) } }
        ask(extensionContext, for: asked.map { $0.host ?? $0.absoluteString }) { completionHandler($0 ? asked : [], nil) }
    }

    func webExtensionController(_ controller: WKWebExtensionController, promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void) {
        let declared = extensionContext.webExtension.allRequestedMatchPatterns.union(extensionContext.webExtension.optionalPermissionMatchPatterns)
        let asked = matchPatterns.intersection(declared)
        ask(extensionContext, for: asked.map(\.string)) { completionHandler($0 ? asked : [], nil) }
    }

    /// Asks you, on the window on screen, whether an extension may have more. Refused when nobody
    /// can answer: no window, a profile not on screen (like the agents' one), or nothing to ask.
    private func ask(_ context: WKWebExtensionContext, for items: [String], answer: @escaping (Bool) -> Void) {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "ExtensionCheck") { answer(false); return }
        #endif
        guard !items.isEmpty, isOnScreen, let window = anchorView?.window else { answer(false); return }
        let name = context.webExtension.displayName ?? context.uniqueIdentifier
        let alert = NSAlert()
        alert.messageText = String(localized: "Allow “\(name)” more access?")
        alert.informativeText = String(localized: "It asks for: \(items.sorted().joined(separator: ", ")).")
        alert.addButton(withTitle: String(localized: "Allow"))
        alert.addButton(withTitle: String(localized: "Don't Allow"))
        alert.beginSheetModal(for: window) { answer($0 == .alertFirstButtonReturn) }
    }

    /// Shows the popup at the top of the page, where Chrome's toolbar button would be.
    func webExtensionController(_ controller: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard let popover = action.popupPopover, let view = anchorView else {
            completionHandler(ExtensionsError.noWindow)
            return
        }
        popover.behavior = .transient
        let edge: NSRectEdge = view.isFlipped ? .maxY : .minY
        let y = view.isFlipped ? view.bounds.minY : view.bounds.maxY - 1
        let anchor = NSRect(x: max(view.bounds.maxX - 44, view.bounds.minX), y: y, width: 1, height: 1)
        popover.show(relativeTo: anchor, of: view, preferredEdge: edge)
        popover.contentViewController?.view.window?.makeKey()
        completionHandler(nil)
    }
}

enum ExtensionsError: LocalizedError {
    case noTab
    case noWindow
    case address(URL)

    var errorDescription: String? {
        switch self {
        case .address(let url): "Extensions may only open web pages, not \(url.scheme ?? "this") addresses."
        case .noTab: "Koru couldn't open a tab for the extension."
        case .noWindow: "Show a page in Koru first."
        }
    }
}

// MARK: - Tabs and the window, as extensions see them

/// A tab of the profile. It keeps the latest `FeaturePage`; the tab itself lives in the browser.
@MainActor
final class ExtensionTab: NSObject, WKWebExtensionTab {
    var page: FeaturePage
    private weak var profile: ExtensionProfile?

    init(page: FeaturePage, profile: ExtensionProfile) {
        self.page = page
        self.profile = profile
    }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { profile?.window }
    func indexInWindow(for context: WKWebExtensionContext) -> Int { profile?.index(of: self) ?? 0 }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { page.webView }
    func title(for context: WKWebExtensionContext) -> String? { page.title }
    func url(for context: WKWebExtensionContext) -> URL? { page.url }
    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool { !page.isLoading }
    func isSelected(for context: WKWebExtensionContext) -> Bool { page.isSelected }
    /// Using it (a click on its popup, a command) grants activeTab for this tab, as in Chrome.
    func shouldGrantPermissionsOnUserGesture(for context: WKWebExtensionContext) -> Bool { true }

    func activate(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        profile?.select(self)
        completionHandler(nil)
    }

    func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        profile?.close(self)
        completionHandler(nil)
    }

    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard ExtensionNavigation.allows(url) else { completionHandler(ExtensionsError.address(url)); return }
        profile?.load(url, in: self)
        completionHandler(nil)
    }

    func reload(fromOrigin: Bool, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        let webView = profile?.wake(self)
        if fromOrigin { webView?.reloadFromOrigin() } else { webView?.reload() }
        completionHandler(nil)
    }

    func goBack(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        profile?.wake(self)?.goBack()
        completionHandler(nil)
    }

    func goForward(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        profile?.wake(self)?.goForward()
        completionHandler(nil)
    }
}

/// Koru's window, as one profile's extensions see it: that profile's tabs.
@MainActor
final class ExtensionWindow: NSObject, WKWebExtensionWindow {
    private weak var profile: ExtensionProfile?

    init(profile: ExtensionProfile) { self.profile = profile }

    private var appWindow: NSWindow? { NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible && $0.canBecomeMain } }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { profile?.orderedTabs ?? [] }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { profile?.activeTab }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState {
        guard let appWindow else { return .normal }
        if appWindow.isMiniaturized { return .minimized }
        if appWindow.styleMask.contains(.fullScreen) { return .fullscreen }
        return .normal
    }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { false }
    func frame(for context: WKWebExtensionContext) -> CGRect { appWindow?.frame ?? .null }
    func screenFrame(for context: WKWebExtensionContext) -> CGRect { appWindow?.screen?.frame ?? .null }

    func focus(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        appWindow?.makeKeyAndOrderFront(nil)
        completionHandler(nil)
    }
}
