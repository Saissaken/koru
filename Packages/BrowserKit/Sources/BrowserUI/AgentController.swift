import BrowserCore
import Foundation
import Observation

/// Who may control Koru (AR-09): the apps allowed over MCP with their tokens (Agents.json), ChatGPT's
/// access over the internet, and the downloads agents started. `AgentServer` and
/// `RemoteAgentServer` read access from here.
@MainActor
@Observable
public final class AgentController {
    /// Apps allowed to control Koru over MCP.
    public private(set) var access: AgentAccess {
        didSet { if access != oldValue { accessStore.save(access, with: .shared) } }
    }
    /// ChatGPT's access over the internet. Never saved, so quitting turns it off.
    public internal(set) var remoteAccess = RemoteAccess()
    /// Downloads agents started: the only ones agents may list, cancel or resume.
    @ObservationIgnored var downloads: Set<Download.ID> = []
    @ObservationIgnored private let accessStore: JSONFileStore<AgentAccess>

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
}
