import Foundation

/// Who asked for a command. Agents work in the background: they never take the user's tab.
public enum CommandSource: Hashable, Sendable {
    case user
    case agent(String)

    public var isAgent: Bool { if case .agent = self { true } else { false } }
}

/// What agents are doing right now, so the UI can show it and the user can follow or stop them.
public struct AgentActivity: Equatable, Sendable {
    /// Tabs agents opened. Shown with a badge; never selected for the user unless following.
    public private(set) var tabs: Set<UUID> = []
    /// The tab agents act on when a command names none.
    public private(set) var focus: UUID?
    public var isPaused = false
    public var isFollowing = false
    public private(set) var client: String?
    public private(set) var lastCommandAt: Date?

    public static let workingWindow: TimeInterval = 20

    public init() {}

    public func isWorking(now: Date = Date()) -> Bool {
        guard !isPaused, let last = lastCommandAt else { return false }
        return now.timeIntervalSince(last) < Self.workingWindow
    }

    public mutating func record(_ client: String, now: Date = Date()) {
        self.client = client
        lastCommandAt = now
    }

    /// The agent opened this tab, or moved to it.
    public mutating func adopt(_ tab: UUID) {
        tabs.insert(tab)
        focus = tab
    }

    public mutating func setFocus(_ tab: UUID?) { focus = tab }

    /// Drops tabs that no longer exist.
    public mutating func keep(only open: Set<UUID>) {
        tabs.formIntersection(open)
        if let focus, !open.contains(focus) { self.focus = nil }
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
