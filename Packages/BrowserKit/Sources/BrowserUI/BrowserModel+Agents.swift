import BrowserCore
import Foundation
import WebEngine

/// How agents' commands differ from the user's: they work on the agent's own tab, open tabs in
/// the background and never move the user's selection, unless the user is following.
extension BrowserModel {
    /// Handles the commands that agents run differently. Nil means: run it as usual.
    /// Everything here works in the agent's profile (`agentSession`), which is the active
    /// profile unless Settings › Agents picks one of their own.
    func runForAgent(_ invocation: CommandInvocation, as agentID: AgentID) async throws -> CommandResult? {
        let session = agentSession
        switch invocation.id {
        case .shortcutsSet, .shortcutsRemove, .shortcutsReset:
            try refuseUserOnlyKeys(invocation)
            return nil
        case .tabsNew:
            let text = invocation.string("text") ?? ""
            guard !text.isEmpty else { throw CommandError.missingArgument("text") }
            return try agentOpen(text, inNewTab: true, as: agentID)
        case .tabsOpen:
            return try agentOpen(invocation.string("text") ?? "", inNewTab: invocation.boolean("newTab") ?? false, as: agentID)
        case .tabsList:
            return try .json(tabInfos(of: session).filter { agent.mayUse($0.id) })
        case .tabsSelect:
            let id = try agentTab(invocation.string("id"), in: session)
            agentFocus(id, as: agentID)
            return try .json(tabInfos(of: session).first { $0.id == id })
        case .tabsClose:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            // The person pinned it: it stays, back on its page.
            if !session.leavePinned(id) { session.close(id) }
        case .tabsReopen:
            if let raw = invocation.string("id") { session.reopenClosedTab(try closedTabID(raw, in: session)) } else { session.reopenClosedTab() }
        case .tabsRecentlyClosed:
            return try .json(closedTabInfos(of: session))
        case .tabsMove:
            let id = try agentTab(invocation.string("id"), in: session)
            session.moveTab(id, to: try index(invocation, count: session.tabs.tabs.count))
            return try .json(tabInfos(of: session).filter { agent.mayUse($0.id) })
        case .tabsRename:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            guard let name = invocation.string("title") else { throw CommandError.missingArgument("title") }
            // A name an agent gives the user's own tab could pass a page off as another site.
            guard agent.tabs.contains(id) else { throw CommandError.unavailable("Agents can rename only the tabs they opened.") }
            session.rename(id, to: name)
            return CommandResult(session.tabs.tab(id)?.displayTitle ?? "")
        case .tabsCopyLink, .tabsDuplicate:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            guard let url = session.tabs.tab(id)?.url else { throw CommandError.unavailable("The tab has no address yet.") }
            // An agent's copy opens in the background, like its other tabs.
            if invocation.id == .tabsDuplicate { return try agentOpen(url.absoluteString, inNewTab: true, as: agentID) }
            return CommandResult(url.absoluteString)
        case .pageReload: try agentPage(agentID).reload()
        case .pageBack: try agentPage(agentID).goBack()
        case .pageForward: try agentPage(agentID).goForward()
        case .pageHistory:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try runHistory(invocation, on: session.page(for: id))
        case .pageGoToHistory:
            return try runHistory(invocation, on: agentPage(agentID))
        case .pageRead, .pageSnapshot:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try await readPage(invocation, in: id, of: session)
        case .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try await runPageTool(invocation, in: id, of: session)
        // Agents read their own profile, never a private session the user has open.
        case .historySearch:
            let limit = min(max(invocation.integer("limit") ?? 20, 1), 100)
            return try .json(session.history.search(invocation.string("query") ?? "", limit: limit))
        case .permissionsList:
            return try .json(session.permissions.infos)
        case .screenshotCapture, .screenshotCopyPage:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try await runScreenshot(invocation, in: session, tab: id, canPick: false)
        case .pageFindText:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            guard let text = invocation.string("text"), !text.isEmpty else { throw CommandError.missingArgument("text") }
            return try await findText(text, in: id, of: session)
        case .pageConsole:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try readConsole(invocation, in: id, of: session)
        case .pageDialog:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try runPageDialog(invocation, in: id, of: session)
        case .pageNetwork:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try await readNetwork(invocation, in: id, of: session)
        case .pageSavePDF:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try await savePDF(of: id, of: session, to: invocation.string("path"), byAgent: true)
        case .favoritesList:
            return try .json(session.library.favorites)
        case .favoritesOpen:
            let key = invocation.string("id")
            guard let favorite = session.library.favorites.first(where: { $0.id.uuidString == key }) else {
                throw CommandError.invalidValue("favorite id", key ?? "")
            }
            return try agentOpen(favorite.url.absoluteString, inNewTab: true, as: agentID)
        case .favoritesMove:
            let key = invocation.string("id")
            guard let favorite = session.library.favorites.first(where: { $0.id.uuidString == key }) else {
                throw CommandError.invalidValue("favorite id", key ?? "")
            }
            session.moveFavorite(favorite.id, to: try index(invocation, count: session.library.favorites.count))
            return try .json(session.library.favorites)
        case .appWhatsNew:
            return showWhatsNew(onScreen: false)
        case .appReleaseNotes:
            return showReleaseNotes(onScreen: false)
        case .appFeedback:
            // Agents get the filled-in address to hand to the person; nothing opens on screen.
            guard let feedback = try feedback(from: invocation) else { throw CommandError.missingArgument("text") }
            return try .json(FeedbackInfo(feedback))
        // Agents see and touch only the downloads they started, never the user's or a private window's.
        case .downloadsStart:
            return try await runDownloads(invocation, in: agentSession, byAgent: true)
        case .downloadsList:
            return try .json(downloads.items.filter { agentDownloads.contains($0.id) }
                .map { DownloadInfo($0, secondsLeft: downloadSpeed.timeLeft(for: $0, at: Date())) })
        case .downloadsCancel, .downloadsResume:
            guard let raw = invocation.string("id"), let id = UUID(uuidString: raw), agentDownloads.contains(id) else {
                throw CommandError.unavailable("Agents can only use the downloads they started.")
            }
            return try await runDownloads(invocation, in: agentSession, byAgent: true)
        case .siteInfo:
            let id = try invocation.string("id").map { try agentTab($0, in: session) } ?? requireAgentFocus(agentID)
            return try .json(await siteInfo(for: id, of: session))
        default:
            return nil
        }
        return CommandResult()
    }

    /// A tab agents may use: one they opened, or one the user shared. Others are refused even
    /// when the id is right, so a prompt-injected agent can't reach the user's signed-in tabs.
    private func agentTab(_ raw: String?, in session: ProfileSession) throws -> Tab.ID {
        let id = try tabID(raw, in: session)
        guard agent.mayUse(id) else {
            throw CommandError.unavailable("That tab is the user's. Ask them to share it with Share Tab with Agents in \(commandBarKeys).")
        }
        return id
    }

    /// A key runs its command as the user, so agents can't give keys to commands only the user may run.
    private func refuseUserOnlyKeys(_ invocation: CommandInvocation) throws {
        if let refusal = commands.agentShortcutRefusal(invocation) { throw CommandError.unavailable(refusal) }
    }

    private func agentOpen(_ text: String, inNewTab: Bool, as agentID: AgentID) throws -> CommandResult {
        guard let url = AddressInput.url(for: text, searchEngine: settings.searchEngine) else {
            throw CommandError.invalidValue("address or search", text)
        }
        guard SiteAddress.isAllowedForAgents(url) else {
            throw CommandError.unavailable("Agents can only open web pages (http and https), not \(url.scheme ?? "this") addresses.")
        }
        let session = agentSession
        let id: Tab.ID
        let focus = agent.focus(for: agentID)
        if !inNewTab, let focus, session.tabs.tab(focus) != nil {
            session.load(url, in: focus)
            id = focus
        } else {
            id = session.openInBackground(url, after: focus)
        }
        agentFocus(id, as: agentID)
        return try .json(["id": id.uuidString, "url": url.absoluteString])
    }

    /// Moves the agent to a tab. The user's view follows only in Follow mode.
    private func agentFocus(_ id: Tab.ID, as agentID: AgentID) {
        agent.adopt(id, by: agentID)
        if agent.isFollowing { showAgentTab(id) }
    }

    /// Shows the agent's tab, switching to the agent profile if it isn't on screen. Only for Follow.
    func showAgentTab(_ id: Tab.ID) {
        // Following never pulls the user out of a private window, nor shows an agent tab in it.
        guard !isPrivate else { return }
        if profiles.agentsWorkApart { switchProfile(to: profiles.agentWorkspaceID) }
        select(id)
    }

    func requireAgentFocus(_ agentID: AgentID) throws -> Tab.ID {
        guard let focus = agent.focus(for: agentID), agentSession.tabs.tab(focus) != nil else {
            throw CommandError.unavailable("No agent tab yet. Open one with tabs_open, or pick one with tabs_select.")
        }
        return focus
    }

    private func agentPage(_ agentID: AgentID) throws -> PageController { agentSession.page(for: try requireAgentFocus(agentID)) }

    /// `page.read` or `page.snapshot`: a slice of the page's text or outline, marked as the website's.
    func readPage(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil) async throws -> CommandResult {
        let kind: PageReadKind = invocation.id == .pageSnapshot ? .snapshot : .text
        let range = try PageReadRange(invocation)
        let page = (session ?? self.session).page(for: id)
        // A tab that was never shown has no size, so nothing on it would count as visible.
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        // A page that is still loading has little text yet.
        for _ in 0..<50 where page.state.isLoading || page.state.url == nil { try await Task.sleep(for: .milliseconds(200)) }
        let content = await page.agentContent(kind)
        let state = page.state
        return try .json(PageReading(kind, id: id, title: state.title, url: state.url, isLoading: state.isLoading, content: content, range: range))
    }

    var agentStatus: AgentStatus {
        AgentStatus(
            client: agent.client, isWorking: agent.isWorking(), isPaused: agent.isPaused,
            isFollowing: agent.isFollowing, focus: agent.focus, tabs: agent.tabs.sorted { $0.uuidString < $1.uuidString },
            profile: profiles.profile(profiles.agentWorkspaceID).map { ProfileInfo(profile: $0, isActive: $0.id == profiles.activeID, isAgentProfile: true) },
            hasOwnProfile: profiles.agentProfileID != nil,
            agents: agent.activeAgents()
        )
    }

    /// Gives an app a new token. Reconnecting the same app replaces its old token.
    @discardableResult
    public func allowAgent(named name: String) -> AgentClient {
        agentAccess.add(name: name)
    }

    public func revokeAgent(_ id: AgentClient.ID) { agentAccess.remove(id) }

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
        return agent.focus(for: agentID).flatMap { agentSession.tabs.tab($0)?.url }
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
