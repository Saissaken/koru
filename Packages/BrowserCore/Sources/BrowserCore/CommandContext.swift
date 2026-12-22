import Foundation

/// Who runs a command and the tab it means when it names none (AR-02). The user's commands work
/// on the window's selected tab and may name any tab. An agent's work on its own focused tab and
/// may name only the tabs it opened or the user shared, so one implementation serves both.
public struct CommandContext: Equatable, Sendable {
    /// The agent that asked, nil for the user.
    public let agent: AgentID?
    /// The tab a command works on when it names none.
    public let defaultTab: UUID?
    /// The tabs the caller may name; nil for every tab.
    public let usableTabs: Set<UUID>?
    /// What a refused tab says.
    let refusal: String

    public static let noTab = "No tab is open."
    public static let noAgentTab = "No agent tab yet. Open one with tabs_open, or pick one with tabs_select."

    /// The user: the selected tab by default, any tab by id.
    public static func user(selected: UUID?) -> CommandContext {
        CommandContext(agent: nil, defaultTab: selected, usableTabs: nil, refusal: "")
    }

    /// An agent: its focused tab by default, and only the tabs agents may use by id.
    public init(agent: AgentID, activity: AgentActivity, refusal: String) {
        self.init(agent: agent, defaultTab: activity.focus(for: agent), usableTabs: activity.tabs.union(activity.sharedTabs), refusal: refusal)
    }

    private init(agent: AgentID?, defaultTab: UUID?, usableTabs: Set<UUID>?, refusal: String) {
        self.agent = agent
        self.defaultTab = defaultTab
        self.usableTabs = usableTabs
        self.refusal = refusal
    }

    public var isAgent: Bool { agent != nil }

    /// Whether the caller may name this tab: any tab for the user, only usable ones for an agent.
    /// Lists like `tabs.list` show an agent only these.
    public func mayUse(_ tab: UUID) -> Bool { usableTabs?.contains(tab) ?? true }

    /// The tab a command names with `raw`, or the default one when it names none. `exists` says
    /// whether a tab is open in the session the command works in.
    public func tab(_ raw: String?, exists: (UUID) -> Bool) throws -> UUID {
        guard raw != nil else {
            guard let defaultTab, exists(defaultTab) else { throw CommandError.unavailable(isAgent ? Self.noAgentTab : Self.noTab) }
            return defaultTab
        }
        return try namedTab(raw, exists: exists)
    }

    /// The tab a command must name, like the one `tabs.select` moves to.
    public func namedTab(_ raw: String?, exists: (UUID) -> Bool) throws -> UUID {
        guard let raw, let id = UUID(uuidString: raw), exists(id) else { throw CommandError.invalidValue("tab id", raw ?? "") }
        if let usableTabs, !usableTabs.contains(id) { throw CommandError.unavailable(refusal) }
        return id
    }
}
