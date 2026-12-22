import Foundation

// Agents: status, connections, shared sign-ins and shared tabs.
extension CommandID {
    // Agents
    public static let agentsStatus: CommandID = "agents.status"
    public static let agentsFollow: CommandID = "agents.follow"
    public static let agentsStop: CommandID = "agents.stop"
    public static let agentsResume: CommandID = "agents.resume"
    public static let agentsConnect: CommandID = "agents.connect"
    public static let agentsDisconnect: CommandID = "agents.disconnect"
    public static let agentsRevoke: CommandID = "agents.revoke"
    public static let agentsProfile: CommandID = "agents.profile"
    public static let agentsRemoteStop: CommandID = "agents.remoteStop"
    public static let agentsRemoteStatus: CommandID = "agents.remoteStatus"
    // Agents: shared sign-ins
    public static let agentsShareSignIn: CommandID = "agents.shareSignIn"
    public static let agentsUnshareSignIn: CommandID = "agents.unshareSignIn"
    public static let agentsSharedSignIns: CommandID = "agents.sharedSignIns"
    public static let agentsSyncSignIns: CommandID = "agents.syncSignIns"
    // Agents: shared tabs
    public static let agentsShareTab: CommandID = "agents.shareTab"
    public static let agentsUnshareTab: CommandID = "agents.unshareTab"
}

extension CommandCatalog {
    static let agentsCommands: [CommandDescriptor] = [
        // Agents
        .init(.agentsStatus, title: "Agent Status", summary: "Whether an agent is working, paused or followed, and its tabs.",
              symbol: "sparkles", showsInCommandBar: false),
        .init(.agentsFollow, title: "Follow Agent", summary: "Shows the agent's tab and keeps showing what it does. Run again to stop following.",
              keywords: ["watch", "agent", "ai", "claude", "codex"], symbol: "eye", availableToAgents: false),
        .init(.agentsStop, title: "Pause Agents", summary: "Pauses agents: their commands are refused until you resume.",
              keywords: ["stop", "pause", "interrupt", "agent", "ai"], symbol: "pause.circle", availableToAgents: false),
        .init(.agentsResume, title: "Resume Agent", summary: "Lets agents run commands again.", keywords: ["agent", "ai", "continue"],
              symbol: "play.circle", availableToAgents: false),
        .init(.agentsConnect, title: "Connect Agent", summary: "Connects an AI app to Koru over MCP: claudeDesktop, claudeCode, codex or chatgpt. ChatGPT connects through a tunnel for an hour; connecting it again keeps the same address for another hour.",
              keywords: ["mcp", "ai", "claude", "codex", "chatgpt"],
              arguments: [.init("client", summary: "claudeDesktop, claudeCode, codex or chatgpt.")], symbol: "link.badge.plus", availableToAgents: false),
        .init(.agentsDisconnect, title: "Disconnect Agents", summary: "Revokes every agent's access and turns the MCP server off.",
              keywords: ["revoke", "mcp", "ai"], symbol: "link.badge.minus", availableToAgents: false, isDestructive: true),
        .init(.agentsRevoke, title: "Revoke Agent", summary: "Revokes one connected app's access, by its name or id, like Claude Code. The others stay connected.",
              keywords: ["revoke", "disconnect", "remove", "mcp", "ai"],
              arguments: [.init("client", summary: "The app's name or id, as Settings › Agents lists it.")],
              symbol: "link.badge.minus", availableToAgents: false, isDestructive: true),
        .init(.agentsProfile, title: "Agent Profile", summary: "Chooses the profile agents work in, so they never touch your tabs: a profile id or name, new for a new one, or active for the one on screen.",
              keywords: ["agent", "ai", "profile", "mcp", "separate"],
              arguments: [.init("profile", summary: "A profile id or name, new, or active.")], symbol: "sparkles", availableToAgents: false),
        .init(.agentsRemoteStop, title: "Disconnect ChatGPT", summary: "Turns off ChatGPT's access over the internet: its connector address stops working at once.",
              keywords: ["chatgpt", "openai", "remote", "tunnel", "mcp", "revoke"], symbol: "network.slash", availableToAgents: false),
        .init(.agentsRemoteStatus, title: "Copy ChatGPT Address", summary: "Copies the ChatGPT connector address, and returns whether ChatGPT's access is on, its address and when it turns off, as JSON.",
              keywords: ["chatgpt", "openai", "remote", "tunnel", "mcp", "connector", "status"], symbol: "network", availableToAgents: false),
        // Agents: shared sign-ins
        .init(.agentsShareSignIn, title: "Share Sign-In with Agents",
              summary: "Copies a site's sign-in (its cookies, subdomains too) from one of your profiles into the agent profile, so agents can use it. Default: the current site, from the active profile.",
              keywords: ["agent", "ai", "share", "login", "sign in", "cookies", "session"],
              arguments: [.init("site", required: false, summary: "A site like github.com. Default: the current page's site."),
                          .init("profile", required: false, summary: "The profile id or name to copy from. Default: the active profile.")],
              symbol: "person.badge.key", availableToAgents: false),
        .init(.agentsUnshareSignIn, title: "Stop Sharing Sign-In with Agents",
              summary: "Stops sharing a site's sign-in and deletes its cookies from the agent profile. Default: the current site.",
              keywords: ["agent", "ai", "unshare", "login", "sign out", "cookies", "remove"],
              arguments: [.init("site", required: false, summary: "A site like github.com. Default: the current page's site.")],
              symbol: "person.badge.minus", availableToAgents: false),
        .init(.agentsSharedSignIns, title: "List Shared Sign-Ins",
              summary: "Lists the sites whose sign-ins agents may use, with the profile each comes from. Never includes cookie values.",
              symbol: "person.2.badge.key", showsInCommandBar: false),
        .init(.agentsSyncSignIns, title: "Sync Agent Sign-Ins",
              summary: "Copies the shared sites' sign-ins into the agent profile again, so agents see the same sign-ins as you. Answers with counts only.",
              keywords: ["agent", "ai", "update", "login", "cookies"], symbol: "arrow.triangle.2.circlepath"),
        // Agents: shared tabs
        .init(.agentsShareTab, title: "Share Tab with Agents",
              summary: "Lets agents read, click and type in one of your tabs. Agents only use the tabs they opened and the ones you share. Default: the current tab.",
              keywords: ["agent", "ai", "share", "tab", "claude", "allow"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "rectangle.badge.person.crop", availableToAgents: false),
        .init(.agentsUnshareTab, title: "Stop Sharing Tab with Agents",
              summary: "Takes a tab back from agents, also one an agent opened. Default: the current tab.",
              keywords: ["agent", "ai", "unshare", "tab", "revoke"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "rectangle.badge.minus", availableToAgents: false),
    ]
}
