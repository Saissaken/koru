import BrowserCore
import Foundation
import WebEngine

/// How agents' commands differ from the user's: they work on the agent's own tab, open tabs in
/// the background and never move the user's selection, unless the user is following.
extension BrowserModel {
    /// Who runs a command and the tab it means (`CommandContext`): the user's selected tab, or the
    /// agent's own focused tab in the agent session.
    func commandContext(for source: CommandSource) -> CommandContext {
        guard let agentID = source.agentID else { return .user(selected: tabs.selectedID) }
        return agentContext(agentID)
    }

    /// The session a command works in: the window's for the user, the agent profile's for agents.
    func commandSession(_ context: CommandContext) -> ProfileSession { context.isAgent ? agentSession : session }

    /// The tab a command means in its session, by `id` or the default one.
    func commandTab(_ invocation: CommandInvocation, _ context: CommandContext) throws -> Tab.ID {
        let session = commandSession(context)
        return try context.tab(invocation.string("id")) { session.tabs.tab($0) != nil }
    }

    /// Agents may use only the tabs they opened or the user shared. Others are refused even when
    /// the id is right, so a prompt-injected agent can't reach the user's signed-in tabs.
    private func agentContext(_ agentID: AgentID) -> CommandContext {
        CommandContext(agent: agentID, activity: agents.activity,
                       refusal: "That tab is the user's. Ask them to share it with Share Tab with Agents in \(commandBarKeys).")
    }

    /// A tab the command must name in its session, like the one `tabs.select` moves to.
    func commandNamedTab(_ raw: String?, _ context: CommandContext) throws -> Tab.ID {
        let session = commandSession(context)
        return try context.namedTab(raw) { session.tabs.tab($0) != nil }
    }

    /// A key runs its command as the user, so agents can't give keys to commands only the user may run.
    /// Every other agent rule comes from `CommandContext` in the command's own runner (AR-02).
    func refuseUserOnlyKeys(_ invocation: CommandInvocation) throws {
        if let refusal = commands.agentShortcutRefusal(invocation) { throw CommandError.unavailable(refusal) }
    }

    /// Opens an address for an agent: in its focused tab, or in a new background tab.
    func agentOpen(_ text: String, inNewTab: Bool, as agentID: AgentID) throws -> CommandResult {
        guard let url = AddressInput.url(for: text, searchEngine: settings.searchEngine) else {
            throw CommandError.invalidValue("address or search", text)
        }
        guard SiteAddress.isAllowedForAgents(url) else {
            throw CommandError.unavailable("Agents can only open web pages (http and https), not \(url.scheme ?? "this") addresses.")
        }
        let session = agentSession
        let id: Tab.ID
        let focus = agents.activity.focus(for: agentID)
        if !inNewTab, let focus, session.tabs.tab(focus) != nil {
            session.load(url, in: focus)
            id = focus
        } else {
            id = session.openInBackground(url, after: focus, byAgent: true)
        }
        agentFocus(id, as: agentID)
        return try .json(["id": id.uuidString, "url": url.absoluteString])
    }

    /// Moves the agent to a tab. The user's view follows only in Follow mode.
    func agentFocus(_ id: Tab.ID, as agentID: AgentID) {
        agents.activity.adopt(id, by: agentID)
        if agents.activity.isFollowing { showAgentTab(id) }
    }

    /// Shows the agent's tab, switching to the agent profile if it isn't on screen. Only for Follow.
    func showAgentTab(_ id: Tab.ID) {
        // Following never pulls the user out of a private window, nor shows an agent tab in it.
        guard !isPrivate else { return }
        if profiles.agentsWorkApart { switchProfile(to: profiles.agentWorkspaceID) }
        select(id)
    }

    /// `page.read` or `page.snapshot`: a slice of the page's text or outline, marked as the website's.
    func readPage(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil) async throws -> CommandResult {
        let kind: PageReadKind = invocation.id == .pageSnapshot ? .snapshot : .text
        let range = try PageReadRange(invocation)
        let page = (session ?? self.session).page(for: id)
        // A tab that was never shown has no size, so nothing on it would count as visible.
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        // A page that is still loading has little text yet.
        for _ in 0..<50 where page.state.isLoading || page.state.url == nil { try await Task.sleep(for: .milliseconds(200)) }
        // A page that waits for its dialog runs no script: say so instead of reading nothing.
        if let dialog = page.agentDialog { throw CommandError.unavailable(dialog.blockingReason) }
        let marker = PageReading.newMarker()
        let content = await page.agentContent(kind, marker: marker)
        let state = page.state
        return try .json(PageReading(kind, id: id, title: state.title, url: state.url, isLoading: state.isLoading,
                                     content: content, range: range, marker: marker))
    }

    var agentStatus: AgentStatus {
        AgentStatus(
            client: agents.activity.client, isWorking: agents.activity.isWorking(), isPaused: agents.activity.isPaused,
            isFollowing: agents.activity.isFollowing, focus: agents.activity.focus, tabs: agents.activity.tabs.sorted { $0.uuidString < $1.uuidString },
            profile: profiles.profile(profiles.agentWorkspaceID).map { ProfileInfo(profile: $0, isActive: $0.id == profiles.activeID, isAgentProfile: true) },
            hasOwnProfile: profiles.agentProfileID != nil,
            agents: agents.activity.activeAgents()
        )
    }

    /// The user's Follow button: show the agent's tab and keep showing it.
    public func toggleFollowAgent() { perform(CommandInvocation(.agentsFollow)) }
    /// The user's Stop button.
    public func stopAgents() { perform(CommandInvocation(.agentsStop)) }
    public func resumeAgents() { perform(CommandInvocation(.agentsResume)) }
}

/// Who runs the command in progress, for code that asks for "the current page" without being told
/// whose: features' status commands and `userAgent.status`. Set by `BrowserModel.run(_:from:)` for
/// the command's own task, so a user's command running at the same time isn't affected.
enum CommandCaller {
    /// The agent running the command, nil for the user.
    @TaskLocal static var agent: AgentID?
}

extension BrowserModel {
    /// The page a command is about: the agent's own tab when an agent runs it, otherwise the tab on
    /// screen. An agent never learns which site the user is looking at (AGT3-2).
    var commandPageURL: URL? {
        guard let agentID = CommandCaller.agent else { return tabs.selected?.url }
        return agents.activity.focus(for: agentID).flatMap { agentSession.tabs.tab($0)?.url }
    }
}

struct AgentStatus: Encodable {
    var client: String?
    var isWorking: Bool
    var isPaused: Bool
    var isFollowing: Bool
    var focus: UUID?
    var tabs: [UUID]
    /// The profile agents work in.
    var profile: ProfileInfo?
    /// True when agents have a profile of their own; false when they use the active one.
    var hasOwnProfile: Bool
    /// Every agent working now, latest first, each with its own tab. `client` and `focus` are the latest one's.
    var agents: [AgentSummary]
}
