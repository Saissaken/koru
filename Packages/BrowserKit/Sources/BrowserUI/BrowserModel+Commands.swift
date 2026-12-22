import AppKit
import BrowserCore
import FeatureKit
import WebEngine
import Foundation

/// Runs a command that needs something outside the model, like a window or the updater.
public typealias CommandHandler = @MainActor (CommandInvocation) async throws -> CommandResult
/// A handler told who runs the command and the tab it means, for window commands agents run too,
/// like `page.findText` (AR-02).
public typealias ContextCommandHandler = @MainActor (CommandInvocation, CommandContext) async throws -> CommandResult

/// Every command runs here, whoever asks: the command bar, the menus, an agent over MCP.
extension BrowserModel {
    /// Lets the app and windows take the commands the model can't run alone.
    public func handle(_ id: CommandID, with handler: @escaping CommandHandler) {
        commandHandlers[id] = { invocation, _ in try await handler(invocation) }
    }

    /// Lets a window take a command that runs once for the user and agents: the context gives the
    /// session and the tab, like the model's own runners.
    public func handle(_ id: CommandID, inContext handler: @escaping ContextCommandHandler) {
        commandHandlers[id] = handler
    }

    /// Forgets agents' tabs that were closed. Writes `agent` only when something changed, since
    /// every sidebar row reads it and this runs after every command.
    private func pruneAgentTabs() {
        guard !agents.activity.tabs.isEmpty || !agents.activity.focusedTabs.isEmpty else { return }
        var pruned = agents.activity
        pruned.keep(only: Set(agentSession.tabs.tabs.map(\.id)))
        if pruned != agents.activity { agents.activity = pruned }
    }

    /// Runs a command. Agents' commands work on their own tabs in the background and never
    /// change what the user sees, unless the user is following them.
    @discardableResult
    public func run(_ invocation: CommandInvocation, from source: CommandSource = .user) async throws -> CommandResult {
        let descriptor = try commands.validate(invocation)
        lastCommand = descriptor.id
        defer { pruneAgentTabs() }
        // While the window is locked, agents wait and the user can only unlock or leave. Agents
        // also wait while the profile they work in is locked.
        if let refusal = ProfileLock.refusal(for: descriptor.id, byAgent: source.agentID != nil, shown: lockTarget,
                                             agentProfile: profiles.agentWorkspaceID, locked: lockedTargets) {
            throw CommandError.unavailable(refusal)
        }
        if let agentID = source.agentID {
            guard descriptor.availableToAgents else { throw CommandError.unavailable("Only the user can run \(descriptor.id).") }
            guard !agents.activity.isPaused else { throw CommandError.unavailable("The user paused agents. Wait until they resume, then try again.") }
            let starting = !agents.activity.isWorking()
            agents.activity.record(agentID)
            // Agents start a task with the sign-ins the user shares with them, fresh.
            if starting {
                await syncSignIns()
                // Tabs agents left behind were throttled when they stopped; they run again.
                agentSession.letPagesRunHidden(agents.activity.tabs)
            }
            try refuseUserOnlyKeys(invocation)
        } else if !PrivateBrowsing.allows(descriptor.id, isPrivate: isPrivate) {
            throw CommandError.unavailable(descriptor.id == .privateClose ? PrivateBrowsing.notOpen : PrivateBrowsing.refusal)
        }
        // Features and runners that ask for "the current page" get the agent's own tab when an agent asks.
        return try await CommandCaller.$agent.withValue(source.agentID) { () async throws -> CommandResult in
            if let feature = features.first(where: { $0.commandIDs.contains(descriptor.id) }) { return try await feature.run(invocation, from: source) }
            if let handler = commandHandlers[descriptor.id] { return try await handler(invocation, commandContext(for: source)) }
            guard let runner = Self.commandRunners[descriptor.id] else {
                throw CommandError.unavailable("\(invocation.id) isn't available here.")
            }
            return try await runner.run(self, invocation, source)
        }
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

    /// What went wrong, in words a person can read, in their language. `CommandError.description`
    /// stays English for agents and the CLI. A reason without values is a catalog key:
    /// `scripts/runtime-strings.py` lists them (docs/LOCALIZATION.md).
    static func message(for error: any Error) -> String {
        guard let error = error as? CommandError else { return error.localizedDescription }
        switch error {
        case .unknownCommand(let id):
            return String(localized: "Unknown command \(id.rawValue).")
        case .missingArgument(let name):
            return String(localized: "Missing argument “\(name)”.")
        case .wrongType(let name, expected: .string):
            return String(localized: "Argument “\(name)” must be text.")
        case .wrongType(let name, expected: .integer):
            return String(localized: "Argument “\(name)” must be a whole number.")
        case .wrongType(let name, expected: .boolean):
            return String(localized: "Argument “\(name)” must be true or false.")
        case .unexpectedArgument(let name):
            return String(localized: "Unknown argument “\(name)”.")
        case .invalidValue(let name, let value):
            return String(localized: "“\(value)” isn't a valid \(name).")
        case .unavailable(let reason):
            // A "%" would be read as a format; such reasons stay as they are.
            return reason.contains("%") ? reason : String(localized: String.LocalizationValue(reason))
        }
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
        case .sitesSetProfileForApp:
            if let app = LinkSource.last {
                profiles.profiles.filter { siteRules.appRule(for: app.bundleID)?.profileID != $0.id }.map {
                    CommandChoice(.string($0.id.uuidString), title: String(localized: "Always Open Links from \(app.name) in \($0.name)"), keywords: [$0.name, app.name])
                }
            } else {
                []
            }
        case .sitesClearProfileForApp:
            siteRules.apps.map { CommandChoice(.string($0.bundleID), title: String(localized: "Stop Opening Links from \($0.name) in a Profile"), keywords: [$0.name]) }
        case .settingsLockAfter:
            ProfileLock.afterChoices.filter { $0 != settings.lockAfterMinutes }.map {
                CommandChoice(.integer($0), title: String(localized: "Lock After \($0) Minutes"))
            }
        case .favoritesOpen, .favoritesRemove, .favoritesResetToSaved:
            session.library.favorites.map { CommandChoice(.string($0.id.uuidString), title: $0.title, keywords: [$0.url.host ?? ""]) }
        case .featuresToggle:
            features.map { feature in
                let on = isEnabled(feature)
                let title = on
                    ? String(localized: "Turn Off \(feature.displayName)")
                    : String(localized: "Turn On \(feature.displayName)")
                return CommandChoice(.string(feature.id), title: title)
            }
        case .importFromBrowser:
            // The browsers without a command of their own; one that isn't here says so.
            [ImportSource.dia, .brave, .edge, .vivaldi, .firefox, .zen, .orion].map {
                CommandChoice(.string($0.rawValue), title: String(localized: "Import from \($0.displayName)"))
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
        case .profilesSetSymbol:
            profileSymbolChoices
        case .profilesDelete:
            profileDeleteChoices
        case .containersRemove:
            containerChoices
        case .userAgentSet, .userAgentSetForSite:
            userAgentChoices(for: descriptor.id)
        case .agentsRevoke:
            agents.access.clients.map { CommandChoice(.string($0.id.uuidString), title: String(localized: "Revoke \($0.name)"), keywords: [$0.name]) }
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
    func position(_ invocation: CommandInvocation) throws -> Int {
        let position = invocation.integer("position") ?? 0
        guard (1...9).contains(position) else { throw CommandError.invalidValue("position", String(position)) }
        return position - 1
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
        let tabs = session.tabsWithLiveTitles
        let agentFocus = agents.activity.focusedTabs
        return tabs.tabs.map { tab in
            TabInfo(
                id: tab.id, title: tab.displayTitle, url: tab.url,
                isSelected: tab.id == tabs.selectedID, isAsleep: !session.isAwake(tab.id), lastActiveAt: tab.lastActiveAt,
                isAgentTab: agents.activity.tabs.contains(tab.id), isAgentFocus: agentFocus.contains(tab.id), folder: tab.folder,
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
