import Foundation

/// Who asked for a command. Agents work in the background: they never take the user's tab.
public enum CommandSource: Hashable, Sendable {
    case user
    /// An agent app, and the connection it came on. Each connection is its own agent with its own
    /// tab, so two agents (or two windows of one app) can work at once. Without a connection, the
    /// app's name is the agent.
    case agent(String, connection: UUID? = nil)

    public var isAgent: Bool { if case .agent = self { true } else { false } }

    /// The agent behind this command, nil for the user.
    public var agentID: AgentID? {
        if case .agent(let client, let connection) = self { AgentID(client, connection: connection) } else { nil }
    }
}

/// One agent at work: an app and, when it has one, its connection.
public struct AgentID: Hashable, Sendable {
    public var client: String
    public var connection: UUID?

    public init(_ client: String, connection: UUID? = nil) {
        self.client = client
        self.connection = connection
    }
}

/// One agent working now, for `agents.status` and the status bar.
public struct AgentSummary: Equatable, Sendable, Encodable {
    public var client: String
    /// The tab this agent acts on when a command names none.
    public var tab: UUID?
    public var lastCommandAt: Date
}

/// What agents are doing right now, so the UI can show it and the user can follow or stop them.
/// Each agent has its own tab, so agents working at the same time don't move each other.
public struct AgentActivity: Equatable, Sendable {
    /// Tabs agents opened. Shown with a badge; never selected for the user unless following.
    public private(set) var tabs: Set<UUID> = []
    /// The user's own tabs the user handed to agents (`agents.shareTab`). Agents may use only
    /// their own tabs and these, so a page that injects instructions can't reach the rest.
    public private(set) var sharedTabs: Set<UUID> = []
    public var isPaused = false
    public var isFollowing = false

    private struct State: Equatable, Sendable {
        var focus: UUID?
        var lastCommandAt: Date?
    }

    private var agents: [AgentID: State] = [:]
    /// Which agent opened or moved to each tab, so pages a tab opens go to the same agent.
    private var owners: [UUID: AgentID] = [:]
    /// The last tab each app used, so a new connection from it (each `koru` command is one)
    /// picks up where it left off.
    private var lastFocusByClient: [String: UUID] = [:]
    /// The agent that ran the last command: the one Follow shows.
    public private(set) var latest: AgentID?

    public static let workingWindow: TimeInterval = 20

    public init() {}

    /// The latest agent's tab: the one Follow shows.
    public var focus: UUID? { latest.flatMap { agents[$0]?.focus } }
    /// The app that ran the last command.
    public var client: String? { latest?.client }
    public var lastCommandAt: Date? { latest.flatMap { agents[$0]?.lastCommandAt } }

    public func isWorking(now: Date = Date()) -> Bool {
        guard !isPaused, let last = lastCommandAt else { return false }
        return now.timeIntervalSince(last) < Self.workingWindow
    }

    /// The tab this agent acts on when a command names none.
    public func focus(for agent: AgentID) -> UUID? { agents[agent]?.focus }

    /// Agents that ran a command in the last `workingWindow` seconds, latest first.
    public func activeAgents(now: Date = Date()) -> [AgentSummary] {
        guard !isPaused else { return [] }
        return agents.compactMap { entry -> AgentSummary? in
            guard let last = entry.value.lastCommandAt, now.timeIntervalSince(last) < Self.workingWindow else { return nil }
            return AgentSummary(client: entry.key.client, tab: entry.value.focus, lastCommandAt: last)
        }
        .sorted { $0.lastCommandAt > $1.lastCommandAt }
    }

    public mutating func record(_ agent: AgentID, now: Date = Date()) {
        var state = agents[agent] ?? State(focus: lastFocusByClient[agent.client])
        state.lastCommandAt = now
        agents[agent] = state
        latest = agent
    }

    /// For one agent known by its app's name.
    public mutating func record(_ client: String, now: Date = Date()) { record(AgentID(client), now: now) }

    /// This agent opened this tab, or moved to it. Without an agent: the latest one.
    public mutating func adopt(_ tab: UUID, by agent: AgentID? = nil) {
        tabs.insert(tab)
        guard let agent = agent ?? latest else { return }
        owners[tab] = agent
        agents[agent, default: State()].focus = tab
        lastFocusByClient[agent.client] = tab
    }

    /// A page in an agent's tab opened a new tab: it belongs to the agent that owns the opener.
    public mutating func adopt(_ tab: UUID, openedFrom opener: UUID) {
        adopt(tab, by: owners[opener])
    }

    public mutating func setFocus(_ tab: UUID?, for agent: AgentID? = nil) {
        guard let agent = agent ?? latest else { return }
        agents[agent, default: State()].focus = tab
    }

    /// Whether agents may read, click or type in this tab.
    public func mayUse(_ tab: UUID) -> Bool { tabs.contains(tab) || sharedTabs.contains(tab) }

    public mutating func share(_ tab: UUID) { sharedTabs.insert(tab) }

    /// Takes a tab back from agents, whether the user shared it or an agent opened it.
    public mutating func unshare(_ tab: UUID) {
        sharedTabs.remove(tab)
        tabs.remove(tab)
        owners[tab] = nil
        lastFocusByClient = lastFocusByClient.filter { $0.value != tab }
        for (id, state) in agents where state.focus == tab { agents[id]?.focus = nil }
    }

    /// Every agent's tab, so none of them is put to sleep while an agent uses it.
    public var focusedTabs: Set<UUID> { Set(agents.values.compactMap(\.focus)) }

    /// The connection closed: the agent is gone, its tabs stay.
    public mutating func forget(_ agent: AgentID) {
        agents[agent] = nil
        owners = owners.filter { $0.value != agent }
        guard latest == agent else { return }
        latest = agents.max { ($0.value.lastCommandAt ?? .distantPast) < ($1.value.lastCommandAt ?? .distantPast) }?.key
    }

    /// Drops tabs that no longer exist.
    public mutating func keep(only open: Set<UUID>) {
        tabs.formIntersection(open)
        sharedTabs.formIntersection(open)
        owners = owners.filter { open.contains($0.key) }
        lastFocusByClient = lastFocusByClient.filter { open.contains($0.value) }
        for (id, state) in agents {
            if let focus = state.focus, !open.contains(focus) { agents[id]?.focus = nil }
        }
    }
}

// MARK: - Access

/// An app allowed to control Koru, with the secret it presents.
public struct AgentClient: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var token: String
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, token: String = AgentClient.newToken(), createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.token = token
        self.createdAt = createdAt
    }

    /// 256 random bits, URL-safe.
    public static func newToken() -> String {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

public struct AgentAccess: Codable, Equatable, Sendable {
    public private(set) var clients: [AgentClient] = []

    public init() {}

    /// Constant-time comparison, so the token can't be guessed byte by byte.
    public func client(token: String) -> AgentClient? {
        let given = Array(token.utf8)
        return clients.first { client in
            let expected = Array(client.token.utf8)
            guard given.count == expected.count else { return false }
            return zip(given, expected).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
        }
    }

    /// Adds a client, replacing one with the same name so reconnecting doesn't pile up tokens.
    @discardableResult
    public mutating func add(name: String) -> AgentClient {
        clients.removeAll { $0.name == name }
        let client = AgentClient(name: name)
        clients.append(client)
        return client
    }

    /// The connected app with this id or name, like "Claude Code" (any case).
    public func client(matching key: String) -> AgentClient? {
        let text = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = UUID(uuidString: text), let client = clients.first(where: { $0.id == id }) { return client }
        return clients.first { $0.name.compare(text, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    public mutating func remove(_ id: UUID) { clients.removeAll { $0.id == id } }
    public mutating func removeAll() { clients.removeAll() }
}

// MARK: - Bridge protocol

/// The `koru` helper talks to the app over 127.0.0.1. The first line is a hello;
/// after an accepted hello, every line is an MCP JSON-RPC message.
public enum AgentBridge {
    public static let port: UInt16 = 47821
    /// Longest line accepted, so a misbehaving client can't exhaust memory.
    public static let maxLineLength = 4 * 1024 * 1024

    /// Longest line accepted before the hello: a hello is a token or a short name.
    public static let maxHelloLength = 65_536

    /// Whether a first line can be a hello at all. Anything else (an HTTP request from a web page,
    /// say) is refused, and nothing after it is read.
    public static func looksLikeHello(_ line: Data) -> Bool {
        line.first == UInt8(ascii: "{")
    }

    /// Cuts a byte stream into lines. Each byte is looked at once, so a peer sending many short
    /// lines can't make it copy the buffer over and over (a cost that grew with the square of the input).
    public struct LineFramer: Sendable {
        private var pending = Data()

        public init() {}

        /// Bytes of a line that hasn't ended yet.
        public var pendingCount: Int { pending.count }

        /// Adds bytes and returns the lines they complete, without the newline. Empty lines are skipped.
        public mutating func append(_ data: Data) -> [Data] {
            pending.append(data)
            var lines: [Data] = []
            var start = pending.startIndex
            while let newline = pending[start...].firstIndex(of: UInt8(ascii: "\n")) {
                if newline > start { lines.append(Data(pending[start..<newline])) }
                start = pending.index(after: newline)
            }
            if start > pending.startIndex { pending.removeSubrange(pending.startIndex..<start) }
            return lines
        }
    }

    public struct Hello: Codable, Equatable, Sendable {
        /// Present when connecting with a token.
        public var token: String?
        /// Present when asking the user for a new token (`koru pair`).
        public var pair: String?
        public init(token: String? = nil, pair: String? = nil) {
            self.token = token
            self.pair = pair
        }
    }

    public struct Reply: Codable, Equatable, Sendable {
        public var ok: Bool
        public var token: String?
        public var error: String?
        public init(ok: Bool, token: String? = nil, error: String? = nil) {
            self.ok = ok
            self.token = token
            self.error = error
        }
    }
}

// MARK: - Client configuration

/// The AI apps Koru can connect to, and how each one finds MCP servers.
public enum AgentClientKind: String, CaseIterable, Sendable, Codable {
    case claudeDesktop, claudeCode, codex
    /// ChatGPT reaches MCP servers only on the internet: it connects through a tunnel the user runs (`RemoteAccess`).
    case chatGPT = "chatgpt"

    public var displayName: String {
        switch self {
        case .claudeDesktop: "Claude"
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .chatGPT: "ChatGPT"
        }
    }

    /// The folder holding the config, relative to the home folder. Claude Code is set up with its own command instead.
    public var configFolder: String? {
        switch self {
        case .claudeDesktop: "Library/Application Support/Claude"
        case .codex: ".codex"
        case .claudeCode, .chatGPT: nil
        }
    }

    public var configFile: String? {
        switch self {
        case .claudeDesktop: "claude_desktop_config.json"
        case .codex: "config.toml"
        case .claudeCode, .chatGPT: nil
        }
    }

    /// For Claude Code: a command to paste in Terminal.
    public func terminalCommand(helper: String, token: String) -> String {
        "claude mcp add --scope user --env KORU_TOKEN=\(token) koru -- \(shellQuote(helper)) mcp"
    }

    /// Returns the config file with Koru's server added or replaced, keeping everything else.
    public func updatedConfig(_ existing: String?, helper: String, token: String) throws -> String {
        switch self {
        case .chatGPT:
            throw CommandError.unavailable("ChatGPT connects through a tunnel, not a config file.")
        case .claudeDesktop, .claudeCode:
            var root: [String: JSONValue] = [:]
            if let existing, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard case .object(let o) = try JSONDecoder().decode(JSONValue.self, from: Data(existing.utf8)) else {
                    throw CommandError.unavailable("The config file isn't a JSON object.")
                }
                root = o
            }
            var servers: [String: JSONValue] = [:]
            if case .object(let s)? = root["mcpServers"] { servers = s }
            servers["koru"] = .object([
                "command": .string(helper),
                "args": .array([.string("mcp")]),
                "env": .object(["KORU_TOKEN": .string(token)]),
            ])
            root["mcpServers"] = .object(servers)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return String(decoding: try encoder.encode(JSONValue.object(root)), as: UTF8.self) + "\n"
        case .codex:
            var lines = (existing ?? "").components(separatedBy: "\n")
            // Drop the old [mcp_servers.koru] table and its sub-tables.
            var kept: [String] = []
            var skipping = false
            for line in lines {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("[") {
                    skipping = t == "[mcp_servers.koru]" || t.hasPrefix("[mcp_servers.koru.")
                }
                if !skipping { kept.append(line) }
            }
            while kept.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { kept.removeLast() }
            lines = kept
            if !lines.isEmpty { lines.append("") }
            lines += [
                "[mcp_servers.koru]",
                "command = \(tomlString(helper))",
                "args = [\"mcp\"]",
                "env = { KORU_TOKEN = \(tomlString(token)) }",
                "",
            ]
            return lines.joined(separator: "\n")
        }
    }

    private func tomlString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

// MARK: - Command line

public enum CommandLineInput {
    /// `koru tabs.open text=example.com newTab=true` → an invocation. Values that look like
    /// booleans or integers become them, unless the command says the argument is a string.
    public static func invocation(_ args: [String], catalog: CommandCatalog = CommandCatalog()) throws -> CommandInvocation {
        guard let first = args.first else { throw CommandError.unavailable("Usage: koru <command> [name=value ...]") }
        let id = CommandID(rawValue: first)
        let descriptor = catalog.descriptor(id)
        var arguments: [String: CommandValue] = [:]
        for pair in args.dropFirst() {
            guard let eq = pair.firstIndex(of: "=") else {
                // A bare value fills the only required argument: `koru tabs.open example.com`.
                guard let only = descriptor?.choiceArgument else { throw CommandError.invalidValue("argument", pair) }
                arguments[only.name] = value(pair, kind: only.kind)
                continue
            }
            let name = String(pair[..<eq])
            let raw = String(pair[pair.index(after: eq)...])
            arguments[name] = value(raw, kind: descriptor?.arguments.first { $0.name == name }?.kind)
        }
        return CommandInvocation(id, arguments)
    }

    /// Text from Koru as it may reach a terminal: without escape and other control characters
    /// (new lines and tabs stay). Results can carry words a website wrote, and an escape
    /// sequence printed raw can rewrite the screen, the window title or the clipboard.
    public static func terminalSafe(_ text: String) -> String {
        let kept = text.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || !CharacterSet.controlCharacters.contains(scalar)
        }
        return String(String.UnicodeScalarView(kept))
    }

    /// Where `koru page.screenshot` saves the picture: `koru-page.screenshot-20261216-041500.jpg`.
    public static func imageFileName(for id: CommandID, image: CommandImage, at date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "koru-\(id.rawValue)-\(formatter.string(from: date)).\(image.fileExtension)"
    }

    static func value(_ raw: String, kind: CommandArgument.Kind?) -> CommandValue {
        switch kind {
        case .string: return .string(raw)
        case .boolean: return raw == "true" || raw == "yes" || raw == "1" ? .boolean(true) : .boolean(false)
        case .integer: return Int(raw).map(CommandValue.integer) ?? .string(raw)
        case nil:
            if raw == "true" || raw == "false" { return .boolean(raw == "true") }
            if let i = Int(raw) { return .integer(i) }
            return .string(raw)
        }
    }
}
