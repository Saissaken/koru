import BrowserCore
import Foundation
import Observation

/// Who may control Koru and what they do (AR-09): the apps allowed over MCP with their tokens
/// (Agents.json), ChatGPT's access over the internet, the downloads agents started, agents' tabs and
/// focus (`activity`) and where pages they open go. `AgentServer` and `RemoteAgentServer` depend on
/// this alone; they reach the app's commands through `host`.
@MainActor
@Observable
public final class AgentController {
    /// Apps allowed to control Koru over MCP.
    public private(set) var access: AgentAccess {
        didSet { if access != oldValue { accessStore.save(access, with: .shared) } }
    }
    /// ChatGPT's access over the internet. Never saved, so quitting turns it off.
    public internal(set) var remoteAccess = RemoteAccess()
    /// What agents are doing, for the indicator and the Follow and Stop buttons.
    public internal(set) var activity = AgentActivity()
    /// Downloads agents started: the only ones agents may list, cancel or resume.
    @ObservationIgnored var downloads: Set<Download.ID> = []
    @ObservationIgnored private let accessStore: JSONFileStore<AgentAccess>
    /// The app agents drive: its commands, and whether it is locked. Set once by `BrowserModel`.
    @ObservationIgnored weak var host: (any AgentHost)?

    init(directory: URL) {
        accessStore = JSONFileStore(url: directory.appendingPathComponent("Agents.json"))
        access = accessStore.load() ?? AgentAccess()
    }

    /// Gives an app a new token. Reconnecting the same app replaces its old token.
    @discardableResult
    public func allow(named name: String) -> AgentClient { access.add(name: name) }

    public func revoke(_ id: AgentClient.ID) { access.remove(id) }

    /// Every app loses its token and ChatGPT's access ends (`agents.disconnect`).
    func disconnectAll() {
        access.removeAll()
        remoteAccess.stop()
    }

    /// Pages that an agent's tab opens (target=_blank, window.open) belong to the agent and stay
    /// in the background, unless the user is following or is looking at that tab (`selected`).
    func pageOpened(_ newTab: Tab.ID, from opener: Tab.ID, selected: Tab.ID?) -> Bool {
        guard activity.tabs.contains(opener), selected != opener else { return true }
        activity.adopt(newTab, openedFrom: opener)
        return activity.isFollowing
    }

    // MARK: The app, for the servers

    /// Every command agents can call, for the MCP tool list.
    var commands: CommandCatalog { host?.commands ?? CommandCatalog() }

    /// Runs an agent's command in the app.
    func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        guard let host else { throw CommandError.unavailable("Koru is closing.") }
        return try await host.run(invocation, from: source)
    }

    /// A locked window doesn't let new apps pair.
    var isLocked: Bool { host?.isLocked ?? true }

    /// The agents' own profile from Settings › Agents, or nil when they use the active one.
    var agentProfile: Profile? { host?.agentProfile }
}

/// What `AgentController` needs from the app: `BrowserModel`.
@MainActor
protocol AgentHost: AnyObject {
    var commands: CommandCatalog { get }
    var isLocked: Bool { get }
    var agentProfile: Profile? { get }
    func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult
}

extension BrowserModel: AgentHost {
    /// What agents are doing. `AgentController` keeps it; this reads and changes it there.
    public internal(set) var agent: AgentActivity {
        get { agents.activity }
        set { agents.activity = newValue }
    }
}
