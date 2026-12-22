import AppKit
import BrowserCore

/// Commands that control agents: follow, pause, shared tabs, remote access and their profile.
extension BrowserModel {
    /// Runs one agent-control command.
    func runAgentControl(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .agentsStatus:
            return try .json(agentStatus)
        case .agentsFollow:
            agents.activity.isFollowing.toggle()
            if agents.activity.isFollowing, let focus = agents.activity.focus { showAgentTab(focus) }
        case .agentsStop:
            agents.activity.isPaused = true
            agents.activity.isFollowing = false
        case .agentsResume:
            agents.activity.isPaused = false
        case .agentsShareTab:
            return try shareTabWithAgents(invocation)
        case .agentsUnshareTab:
            agents.activity.unshare(try invocation.string("id").map(tabID) ?? requireSelected())
            return CommandResult("Agents can no longer use this tab.")
        case .agentsDisconnect:
            agents.disconnectAll()
        case .agentsRevoke:
            let key = invocation.string("client") ?? ""
            guard let client = agents.access.client(matching: key) else { throw CommandError.invalidValue("client", key) }
            agents.revoke(client.id)
            return CommandResult(String(localized: "Revoked \(client.name)."))
        case .agentsRemoteStop:
            agents.remoteAccess.stop()
        case .agentsRemoteStatus:
            if agents.remoteAccess.isActive(), let url = agents.remoteAccess.connectorURL {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
            return try .json(agents.remoteAccess.status)
        case .agentsProfile:
            let key = invocation.string("profile") ?? ""
            guard let choice = AgentProfileChoice(key, in: profiles) else { throw CommandError.invalidValue("profile", key) }
            setAgentProfile(choice)
            await syncSignIns()
            return try .json(agentStatus)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    /// `agents.shareTab`: lets agents use one of the user's tabs in their profile.
    func shareTabWithAgents(_ invocation: CommandInvocation) throws -> CommandResult {
        guard !isPrivate else { throw CommandError.unavailable("Agents never see a private window.") }
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        guard agentSession === session else { throw CommandError.unavailable("Agents work in another profile, so they can't use this tab.") }
        agents.activity.share(id)
        return CommandResult("Agents can use this tab now.")
    }
}

extension BrowserModel {
    static let agentControlCommands = [
        CommandRunner([.agentsStatus, .agentsFollow, .agentsStop, .agentsResume, .agentsShareTab, .agentsUnshareTab,
                       .agentsDisconnect, .agentsRevoke, .agentsRemoteStop, .agentsRemoteStatus, .agentsProfile]) { model, invocation, _ in
            try await model.runAgentControl(invocation)
        },
    ]
}
