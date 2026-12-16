import AppKit
import BrowserCore
import FeatureKit
import WebEngine
import Foundation

/// Runs a command that needs something outside the model, like a window or the updater.
public typealias CommandHandler = @MainActor (CommandInvocation) async throws -> CommandResult

/// Every command runs here, whoever asks: the command bar, the menus, an agent over MCP.
extension BrowserModel {
    /// Lets the app and windows take the commands the model can't run alone.
    public func handle(_ id: CommandID, with handler: @escaping CommandHandler) {
        commandHandlers[id] = handler
    }

    /// Forgets agents' tabs that were closed. Writes `agent` only when something changed, since
    /// every sidebar row reads it and this runs after every command.
    private func pruneAgentTabs() {
        guard !agent.tabs.isEmpty || !agent.focusedTabs.isEmpty else { return }
        var pruned = agent
        pruned.keep(only: Set(agentSession.tabs.tabs.map(\.id)))
        if pruned != agent { agent = pruned }
    }

    /// Runs a command. Agents' commands work on their own tabs in the background and never
    /// change what the user sees, unless the user is following them.
    @discardableResult
    public func run(_ invocation: CommandInvocation, from source: CommandSource = .user) async throws -> CommandResult {
        let descriptor = try commands.validate(invocation)
        lastCommand = descriptor.id
        defer { pruneAgentTabs() }
        if let agentID = source.agentID {
            guard descriptor.availableToAgents else { throw CommandError.unavailable("Only the user can run \(descriptor.id).") }
            guard !agent.isPaused else { throw CommandError.unavailable("The user paused agents. Wait until they resume, then try again.") }
            let starting = !agent.isWorking()
            agent.record(agentID)
            // Agents start a task with the sign-ins the user shares with them, fresh.
            if starting {
                await syncSignIns()
                // Tabs agents left behind were throttled when they stopped; they run again.
                agentSession.letPagesRunHidden(agent.tabs)
            }
            if let result = try await runForAgent(invocation, as: agentID) { return result }
        } else if !PrivateBrowsing.allows(descriptor.id, isPrivate: isPrivate) {
            throw CommandError.unavailable(descriptor.id == .privateClose ? PrivateBrowsing.notOpen : PrivateBrowsing.refusal)
        }
        if let feature = features.first(where: { $0.commandIDs.contains(descriptor.id) }) { return try await feature.run(invocation, from: source) }
        if let handler = commandHandlers[descriptor.id] { return try await handler(invocation) }
        return try await runBuiltIn(invocation, from: source)
    }

    /// Runs a command from the command bar, a menu, a shortcut or a button. Errors show as a toast
    /// that says what went wrong. `showsResult` also shows a short sentence the command answers with,
    /// for commands the person picked in ⌘T, where nothing else on screen may change.
    public func perform(_ invocation: CommandInvocation, showsResult: Bool = false) {
        Task {
            let toastBefore = toast?.id
            do {
                let result = try await run(invocation)
                // A command that showed its own toast, like "Link Copied", already said what it did.
                guard showsResult, toast?.id == toastBefore, let text = Self.toastText(for: result) else { return }
                showToast(text)
            } catch is CancellationError {
                return
            } catch {
                showToast(Self.message(for: error), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    /// A result worth a toast: one short sentence, not data like JSON or a list.
    private static func toastText(for result: CommandResult) -> String? {
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != "Done.", text != "Cancelled.", text.count <= 120,
              !text.hasPrefix("["), !text.hasPrefix("{"), !text.contains("\n")
        else { return nil }
        return text
    }

    /// What went wrong, in words a person can read.
    private static func message(for error: any Error) -> String {
        if let error = error as? CommandError { return error.description }
        return error.localizedDescription
    }

    private func runBuiltIn(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        switch invocation.id {
        // Tabs
        case .tabsNew:
            if let text = invocation.string("text"), !text.isEmpty {
                try openText(text, inNewTab: true)
            } else {
                newTab()
            }
        case .tabsOpen:
            try openText(invocation.string("text") ?? "", inNewTab: invocation.boolean("newTab") ?? false)
        case .tabsList:
            return try .json(tabInfos(of: session))
        case .tabsSelect, .tabsCloseSelected, .tabsMoveSelected:
            return try runTabSelection(invocation)
        case .tabsClose:
            close(try invocation.string("id").map(tabID) ?? requireSelected(), undoable: !source.isAgent)
        case .tabsReopen:
            if let raw = invocation.string("id") { session.reopenClosedTab(try closedTabID(raw, in: session)) } else { reopenClosedTab() }
        case .tabsRecentlyClosed:
            openCommandBar(.recentlyClosed)
        case .tabsArchive, .tabsRestoreArchived, .settingsArchiveAfter:
            return try runArchiveCommand(invocation)
        case .tabsNext:
            selectListedTab(offset: 1)
        case .tabsPrevious:
            selectListedTab(offset: -1)
        case .tabsRecentNext:
            try switchToRecentTab(step: 1)
        case .tabsRecentPrevious:
            try switchToRecentTab(step: -1)
        case .tabsEditAddress:
            openCommandBar(.currentTab)
        case .tabsSelectPosition:
            selectListedTab(position: try position(invocation))
        case .tabsMove:
            let id = try tabID(invocation.string("id"))
            moveTab(id, to: try index(invocation, count: tabs.tabs.count))
            if let folder = invocation.string("folder") { session.editFolders { $0.setFolder(of: id, to: folder) } }
            return try .json(tabInfos(of: session))
        case .foldersCreate, .foldersRename, .foldersDelete, .foldersToggle, .foldersMoveToFolder, .tabsMoveToFolder:
            return try runFolderCommand(invocation)
        case .tabsCopyLink, .tabsDuplicate, .tabsCloseOthers, .tabsCloseBelow, .tabsRename, .favoritesToggle:
            return try runTabMenu(invocation, from: source)
        case .tabsOpenInContainer, .containersList, .containersRemove: return try await runContainerCommand(invocation)
        // Page
        case .pageReload: try requirePage().reload()
        case .pageBack: try requirePage().goBack()
        case .pageForward: try requirePage().goForward()
        case .pageZoomIn, .pageZoomOut, .pageActualSize, .siteZoom, .tabsMute:
            return try runSoundAndZoom(invocation)
        case .pageStop: try requirePage().stopLoading()
        case .pageHistory:
            let page = try invocation.string("id").map { session.page(for: try tabID($0)) } ?? requirePage()
            return try runHistory(invocation, on: page)
        case .pageGoToHistory:
            return try runHistory(invocation, on: requirePage())
        case .mediaPlayPause, .mediaShowPlaying:
            return try await runMedia(invocation)
        case .mediaPictureInPicture:
            return await togglePictureInPicture()
        // Favorites
        case .favoritesRemove: return try removeFavorite(invocation)
        case .favoritesList:
            return try .json(favorites)
        case .favoritesOpen:
            let id = invocation.string("id")
            guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
                throw CommandError.invalidValue("favorite id", id ?? "")
            }
            openFavorite(favorite)
        case .favoritesResetToSaved: try resetFavorite(invocation)
        case .favoritesMove:
            let id = invocation.string("id")
            guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
                throw CommandError.invalidValue("favorite id", id ?? "")
            }
            moveFavorite(favorite.id, to: try index(invocation, count: favorites.count))
            return try .json(favorites)
        // History
        case .historySearch:
            let limit = min(max(invocation.integer("limit") ?? 20, 1), 100)
            return try .json(session.history.search(invocation.string("query") ?? "", limit: limit))
        case .historyClear:
            session.clearHistory()
            FaviconStore.shared.clear()
            return CommandResult(String(localized: "History cleared."))
        case .privacyClearWebsiteData:
            return try await clearWebsiteData(site: invocation.string("site"))
        // Window
        case .sidebarToggle:
            settings.isSidebarVisible.toggle()
        case .sidebarSwitchSide:
            settings.sidebarPosition = settings.sidebarPosition == .leading ? .trailing : .leading
        case .sidebarSetWidth: return setSidebarWidth(invocation)
        // Split view
        case .splitOpen, .splitAdd, .splitClose, .splitSwap, .splitFocusOther, .splitResize:
            try runSplit(invocation)
        // Profiles
        case .profilesList:
            return try .json(profiles.profiles.map { profileInfo($0) })
        case .profilesSwitch:
            let key = invocation.string("profile") ?? ""
            guard let profile = profiles.find(key) else { throw CommandError.invalidValue("profile", key) }
            switchProfile(to: profile.id)
        case .profilesMove, .profilesSetColor:
            return try runProfileEdit(invocation)
        case .profilesNew:
            addProfile()
            if let name = invocation.string("name"), !name.isEmpty {
                updateProfile(profiles.activeID) { $0.name = name }
            }
            return try .json(profileInfo(activeProfile))
        case .profilesSwitchPosition:
            let position = try position(invocation)
            guard profiles.profiles.indices.contains(position) else { throw CommandError.unavailable("There is no profile \(position + 1).") }
            switchProfile(position: position)
        case .profilesNext, .profilesPrevious:
            let step = invocation.id == .profilesNext ? 1 : -1
            guard switchProfile(step: step) else {
                throw CommandError.unavailable(step > 0 ? "This is the last profile." : "This is the first profile.")
            }
        // Sites that always open in a profile
        case .sitesSetProfile, .sitesClearProfile, .sitesList:
            return try runSiteRuleCommand(invocation)
        // Settings
        case .settingsSearchEngine:
            let key = invocation.string("engine") ?? ""
            guard let engine = SearchEngine.builtIn.first(where: { $0.id.caseInsensitiveCompare(key) == .orderedSame }) else {
                throw CommandError.invalidValue("search engine", key)
            }
            settings.searchEngine = engine
        case .searchShortcutsAdd, .searchShortcutsRemove, .searchShortcutsList:
            return try await runSearchShortcut(invocation, from: source)
        case .settingsHibernation:
            let minutes = invocation.integer("minutes") ?? -1
            guard Hibernation.choices.contains(minutes) else { throw CommandError.invalidValue("number of minutes", String(minutes)) }
            settings.hibernateAfterMinutes = minutes
        case .settingsConfirmQuit:
            settings.confirmsQuit = invocation.boolean("enabled") ?? !settings.confirmsQuit
            return CommandResult(settings.confirmsQuit ? "⌘Q asks before quitting." : "⌘Q quits right away.")
        case .settingsSwipeNavigation:
            settings.swipesBetweenPages = invocation.boolean("enabled") ?? !settings.swipesBetweenPages
            return CommandResult(settings.swipesBetweenPages ? "Swipe goes back and forward." : "Swipe is off.")
        case .settingsHandoff:
            settings.handsOffPages = invocation.boolean("enabled") ?? !settings.handsOffPages
            return CommandResult(settings.handsOffPages ? "The current tab shows up on your iPhone and iPad." : "Handoff is off.")
        case .settingsHTTPSUpgrade:
            settings.upgradesToHTTPS = invocation.boolean("enabled") ?? !settings.upgradesToHTTPS
            return CommandResult(settings.upgradesToHTTPS ? "http:// addresses try HTTPS first." : "http:// addresses load as they are.")
        case .onboardingShow:
            showOnboarding()
        case .featuresList:
            return try .json(features.map { FeatureInfo(id: $0.id, name: $0.displayName, summary: $0.summary, isEnabled: isEnabled($0)) })
        case .featuresToggle:
            let key = invocation.string("feature") ?? ""
            guard let feature = features.first(where: { $0.id == key }) else { throw CommandError.invalidValue("feature", key) }
            setEnabled(feature, invocation.boolean("enabled") ?? !isEnabled(feature))
        case .updatesChannel:
            let key = invocation.string("channel") ?? ""
            guard let channel = UpdateChannel(rawValue: key.lowercased()) else { throw CommandError.invalidValue("channel", key) }
            settings.updateChannel = channel
        // Page content
        case .pageRead, .pageSnapshot:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            return try await readPage(invocation, in: id)
        case .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress:
            return try await runPageTool(invocation, in: try invocation.string("id").map(tabID) ?? requireSelected())
        // Agents
        case .agentsStatus:
            return try .json(agentStatus)
        case .agentsFollow:
            agent.isFollowing.toggle()
            if agent.isFollowing, let focus = agent.focus { showAgentTab(focus) }
        case .agentsStop:
            agent.isPaused = true
            agent.isFollowing = false
        case .agentsResume:
            agent.isPaused = false
        case .agentsShareTab:
            return try shareTabWithAgents(invocation)
        case .agentsUnshareTab:
            agent.unshare(try invocation.string("id").map(tabID) ?? requireSelected())
            return CommandResult("Agents can no longer use this tab.")
        case .agentsDisconnect:
            agentAccess.removeAll()
            remoteAccess.stop()
        case .agentsRemoteStop:
            remoteAccess.stop()
        case .agentsRemoteStatus:
            if remoteAccess.isActive(), let url = remoteAccess.connectorURL {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
            return try .json(remoteAccess.status)
        case .agentsProfile:
            let key = invocation.string("profile") ?? ""
            guard let choice = AgentProfileChoice(key, in: profiles) else { throw CommandError.invalidValue("profile", key) }
            setAgentProfile(choice)
            await syncSignIns()
            return try .json(agentStatus)
        // Site permissions
        case .permissionsList, .permissionsSet, .permissionsReset, .siteJavaScript, .permissionsOpenBlockedPopUp:
            return try runPermissionCommand(invocation)
        case .permissionsReviewRequest:
            return try await reviewPermissionRequest()
        case .agentsShareSignIn, .agentsUnshareSignIn, .agentsSharedSignIns, .agentsSyncSignIns:
            return try await runSignInCommand(invocation)
        // App
        case .appWhatsNew:
            return showWhatsNew()
        case .appReleaseNotes:
            return showReleaseNotes()
        // Mac integration and developer tools
        case .appMakeDefaultBrowser:
            return try await makeDefaultBrowser()
        case .pageInspect:
            try requirePage().showInspector()
        case .devShowConsole:
            try requirePage().showConsole()
        case .devEmptyCaches:
            return await emptyCaches()
        case .devDisableCaches:
            return await disableCaches(invocation)
        case .devResponsive:
            return try setResponsive(invocation)
        case .pageNetwork:
            return try await readNetwork(invocation, in: try invocation.string("id").map(tabID) ?? requireSelected(), of: session)
        case .pageConsole:
            return try readConsole(invocation, in: try invocation.string("id").map(tabID) ?? requireSelected(), of: session)
        // Private browsing
        case .privateOpen, .privateClose:
            return try runPrivateCommand(invocation)
        // Web compatibility
        case .userAgentStatus, .userAgentSet, .userAgentSetForSite:
            return try await runUserAgent(invocation)
        // Downloads
        case .downloadsShow, .downloadsHide, .downloadsList, .downloadsStart, .downloadsOpen, .downloadsReveal, .downloadsCancel, .downloadsClear,
             .downloadsResume, .settingsDownloadFolder, .settingsAskWhereToSave:
            return try await runDownloads(invocation)
        // Screenshots
        case .screenshotCapture, .screenshotCopyPage:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            return try await runScreenshot(invocation, in: session, tab: id, canPick: invocation.string("id") == nil)
        // Undo
        case .toastUndo:
            try undoFromToast()
        // Watched pages
        case .watchAdd, .watchList, .watchRemove, .watchCheck:
            return try await runPageWatch(invocation, from: source)
        // Keyboard shortcuts
        case .shortcutsShow:
            return try await run(CommandInvocation(.settingsOpen, ["pane": .string(SettingsPane.shortcuts.rawValue)]))
        case .shortcutsList, .shortcutsSet, .shortcutsRemove, .shortcutsReset:
            return try runShortcutCommand(invocation)
        // Site security
        case .siteInfo, .siteCertificate, .siteVisitAnyway, .siteContinueOverHTTP, .siteClearData:
            return try await runSiteCommand(invocation)
        // Search by meaning
        case .searchMeaning, .searchMeaningStatus:
            return try await runSemanticCommand(invocation)
        // Ask
        case .commandBarAsk:
            return try await ask(invocation.string("text") ?? "")
        case .settingsNaturalLanguage:
            settings.naturalLanguageCommands = invocation.boolean("enabled") ?? !settings.naturalLanguageCommands
            return CommandResult(settings.naturalLanguageCommands ? "⌘T offers to do what a sentence asks." : "Natural-language commands are off.")
        // Import from other browsers
        case .importSources, .importArc, .importChrome, .importSafari:
            return try await runImportCommand(invocation, from: source)
        // Help
        case .commandsList:
            return try .json(commands.descriptors.map(CommandInfo.init))
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    // MARK: Command bar

    /// What the command bar can run right now, with choices like the other profiles.
    var commandEntries: [CommandEntry] {
        let privateNow = isPrivate
        return commands.entries { [self] descriptor in commandChoices(for: descriptor) }
            .filter { PrivateBrowsing.offers($0.invocation.id, isPrivate: privateNow) }
            .filter { entry in
                features.first { $0.commandIDs.contains(entry.invocation.id) }?.showsInCommandBar(entry.invocation.id) ?? true
            }
    }

    /// The choices ⌘T offers for a command's one required argument, like the other profiles.
    func commandChoices(for descriptor: CommandDescriptor) -> [CommandChoice] {
        switch descriptor.id {
        case .profilesSwitch:
            profiles.profiles.filter { $0.id != profiles.activeID }
                .map { CommandChoice(.string($0.id.uuidString), title: $0.name) }
        case .sitesSetProfile:
            if let url = tabs.selected?.url, let site = SiteProfileRules.site(for: url) {
                profiles.profiles.filter { siteRules.rule(forSite: site)?.profileID != $0.id }.map {
                    CommandChoice(.string($0.id.uuidString), title: String(localized: "Always Open \(site) in \($0.name)"), keywords: [$0.name])
                }
            } else {
                []
            }
        case .favoritesOpen, .favoritesRemove, .favoritesResetToSaved:
            favorites.map { CommandChoice(.string($0.id.uuidString), title: $0.title, keywords: [$0.url.host ?? ""]) }
        case .featuresToggle:
            features.map { feature in
                let on = isEnabled(feature)
                let title = on
                    ? String(localized: "Turn Off \(feature.displayName)")
                    : String(localized: "Turn On \(feature.displayName)")
                return CommandChoice(.string(feature.id), title: title)
            }
        case .settingsSearchEngine:
            SearchEngine.builtIn.filter { $0 != settings.searchEngine }
                .map { CommandChoice(.string($0.id), title: $0.name) }
        case .settingsHibernation:
            Hibernation.choices.filter { $0 != settings.hibernateAfterMinutes }.map { minutes in
                CommandChoice(.integer(minutes), title: minutes == 0 ? String(localized: "Never") : String(localized: "\(minutes) Minutes"))
            }
        case .settingsArchiveAfter:
            ArchiveAfter.allCases.filter { $0 != settings.archiveAfter }.map { CommandChoice(.string($0.rawValue), title: $0.choiceTitle) }
        case .agentsProfile:
            agentProfileChoices
        case .profilesSetColor:
            profileColorChoices
        case .containersRemove:
            containerChoices
        case .userAgentSet, .userAgentSetForSite:
            userAgentChoices(for: descriptor.id)
        case .agentsConnect:

            AgentClientKind.allCases.map { CommandChoice(.string($0.rawValue), title: String(localized: "Connect \($0.displayName)")) }
        case .updatesChannel:
            UpdateChannel.allCases.filter { $0 != settings.updateChannel }.map { channel in
                CommandChoice(.string(channel.rawValue), title: channel == .nightly ? String(localized: "Nightly") : String(localized: "Stable"))
            }
        case .downloadsStart, .downloadsOpen, .downloadsReveal, .downloadsCancel, .downloadsResume:
            downloadChoices(for: descriptor.id)
        case .permissionsSet:
            permissionChoices
        case .permissionsOpenBlockedPopUp:
            blockedPopUpChoices
        case .siteZoom:
            siteZoomChoices
        case .pageGoToHistory:
            historyChoices
        case .watchRemove:
            watchChoices
        case .searchShortcutsRemove:
            searchShortcutChoices
        default:
            features.first { $0.commandIDs.contains(descriptor.id) }?.commandChoices(for: descriptor.id) ?? []
        }
    }

    // MARK: Helpers

    /// A 1-based `position` argument from 1 to 9, as a 0-based index.
    private func position(_ invocation: CommandInvocation) throws -> Int {
        let position = invocation.integer("position") ?? 0
        guard (1...9).contains(position) else { throw CommandError.invalidValue("position", String(position)) }
        return position - 1
    }

    private func openText(_ text: String, inNewTab: Bool) throws {
        guard let url = settings.searchShortcuts.url(for: text) ?? AddressInput.url(for: text, searchEngine: settings.searchEngine) else {
            throw CommandError.invalidValue("address or search", text)
        }
        commandBar = nil
        if inNewTab { openInNewTab(url) } else { go(to: text) }
    }

    func tabID(_ raw: String?) throws -> Tab.ID { try tabID(raw, in: session) }

    func tabID(_ raw: String?, in session: ProfileSession) throws -> Tab.ID {
        guard let raw, let id = UUID(uuidString: raw), session.tabs.tab(id) != nil else {
            throw CommandError.invalidValue("tab id", raw ?? "")
        }
        return id
    }

    /// A tab of `tabs.recentlyClosed`, refused once it's open again or forgotten.
    func closedTabID(_ raw: String, in session: ProfileSession) throws -> Tab.ID {
        guard let id = UUID(uuidString: raw), session.recentlyClosedTabs.contains(where: { $0.id == id }) else {
            throw CommandError.invalidValue("closed tab id", raw)
        }
        return id
    }

    /// The closed tabs as JSON: `tabs.reopen` takes their ids.
    func closedTabInfos(of session: ProfileSession) -> [ClosedTabInfo] {
        session.recentlyClosedTabs.map { ClosedTabInfo(id: $0.id, title: $0.displayTitle, url: $0.url) }
    }

    /// A 0-based position for the move commands, refused when it's outside the list.
    func index(_ invocation: CommandInvocation, count: Int) throws -> Int {
        let index = invocation.integer("index") ?? -1
        guard (0..<count).contains(index) else { throw CommandError.invalidValue("index (0 to \(count - 1))", String(index)) }
        return index
    }

    func requireSelected() throws -> Tab.ID {
        guard let id = tabs.selectedID else { throw CommandError.unavailable("No tab is open.") }
        return id
    }

    /// `favorites.remove`: the active profile's favorite with the `id` argument; answers the favorites left.
    private func removeFavorite(_ invocation: CommandInvocation) throws -> CommandResult {
        let id = invocation.string("id")
        guard let favorite = favorites.first(where: { $0.id.uuidString == id }) else {
            throw CommandError.invalidValue("favorite id", id ?? "")
        }
        removeFavorite(favorite.id)
        return try .json(favorites)
    }

    /// `favorites.resetToSaved`: the favorite with the `id` argument, or the one owning the current tab.
    private func resetFavorite(_ invocation: CommandInvocation) throws {
        let favorite: Favorite?
        if let id = invocation.string("id") {
            favorite = favorites.first { $0.id.uuidString == id }
            guard favorite != nil else { throw CommandError.invalidValue("favorite id", id) }
        } else {
            favorite = tabs.selectedID.flatMap { session.library.favorite(owning: $0) }
        }
        guard let favorite else { throw CommandError.unavailable("The current tab isn't a favorite.") }
        resetFavorite(favorite)
    }

    private func requirePage() throws -> PageController {
        guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
        return page
    }

    /// ⌘T entries for `agents.profile`: every profile agents could move to, a new one, or back to the active one.
    private var agentProfileChoices: [CommandChoice] {
        var choices = profiles.profiles.filter { $0.id != profiles.agentProfileID }.map { profile in
            CommandChoice(.string(profile.id.uuidString), title: String(localized: "Agents Work in \(profile.name)"))
        }
        choices.append(CommandChoice(.string(AgentProfileChoice.new.argument), title: String(localized: "New Profile for Agents")))
        if profiles.agentProfileID != nil {
            choices.append(CommandChoice(.string(AgentProfileChoice.active.argument), title: String(localized: "Agents Work in the Active Profile")))
        }
        return choices
    }

    func profileInfo(_ profile: Profile) -> ProfileInfo {
        ProfileInfo(profile: profile, isActive: profile.id == profiles.activeID, isAgentProfile: profile.id == profiles.agentProfileID)
    }

    func tabInfos(of session: ProfileSession) -> [TabInfo] {
        let tabs = session.tabs
        let agentFocus = agent.focusedTabs
        return tabs.tabs.map { tab in
            TabInfo(
                id: tab.id, title: tab.displayTitle, url: tab.url,
                isSelected: tab.id == tabs.selectedID, isAsleep: !session.isAwake(tab.id), lastActiveAt: tab.lastActiveAt,
                isAgentTab: agent.tabs.contains(tab.id), isAgentFocus: agentFocus.contains(tab.id), folder: tab.folder,
                container: session.containers.container(tab.containerID)?.name
            )
        }
    }
}

// MARK: - What data commands return

struct ClosedTabInfo: Encodable {
    var id: UUID
    var title: String
    var url: URL?
}

struct TabInfo: Encodable {
    var id: UUID
    var title: String
    var url: URL?
    var isSelected: Bool
    var isAsleep: Bool
    var lastActiveAt: Date
    /// Opened by an agent.
    var isAgentTab: Bool
    /// The tab an agent acts on when a command names none. Each agent working at once has its own.
    var isAgentFocus: Bool
    /// The sidebar folder it's in, like "Work". Nil at the top level.
    var folder: String?
    /// The container whose sign-ins it uses (`tabs.openInContainer`). Nil: the profile's own.
    var container: String?
}

struct ProfileInfo: Encodable {
    var id: UUID
    var name: String
    var isActive: Bool
    /// The profile agents work in, chosen in Settings › Agents.
    var isAgentProfile: Bool
    /// The sidebar tint, like `blue`; absent when the profile has none.
    var color: String?
    init(profile: Profile, isActive: Bool, isAgentProfile: Bool) {
        id = profile.id
        name = profile.name
        color = profile.color?.rawValue
        self.isActive = isActive
        self.isAgentProfile = isAgentProfile
    }
}

struct FeatureInfo: Encodable {
    var id: String
    var name: String
    var summary: String
    var isEnabled: Bool
}

struct CommandInfo: Encodable {
    var id: String
    var title: String
    var summary: String
    var arguments: ArgumentSchema
    init(_ descriptor: CommandDescriptor) {
        id = descriptor.id.rawValue
        title = descriptor.title
        summary = descriptor.summary
        arguments = ArgumentSchema(descriptor)
    }
}

extension BrowserModel {
    /// `sidebar.setWidth`: the width in points, or the default without one.
    func setSidebarWidth(_ invocation: CommandInvocation) -> CommandResult {
        settings.sidebarWidth = invocation.integer("width").map(Double.init) ?? BrowserSettings.defaultSidebarWidth
        return CommandResult(String(localized: "Sidebar width: \(Int(settings.sidebarWidth)) points."))
    }

    /// `agents.shareTab`: lets agents use one of the user's tabs in their profile.
    func shareTabWithAgents(_ invocation: CommandInvocation) throws -> CommandResult {
        guard !isPrivate else { throw CommandError.unavailable("Agents never see a private window.") }
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        guard agentSession === session else { throw CommandError.unavailable("Agents work in another profile, so they can't use this tab.") }
        agent.share(id)
        return CommandResult("Agents can use this tab now.")
    }
}
