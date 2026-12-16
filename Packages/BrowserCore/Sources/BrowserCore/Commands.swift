import Foundation

// Every action in the browser is a command, declared once here.
// The command bar, the MCP server and the command line all list and run
// the same commands, so nothing is reachable only by clicking.

/// A stable, dotted name such as `tabs.new`. Never rename one: agents and scripts depend on it.
public struct CommandID: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public var description: String { rawValue }

    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

public struct CommandArgument: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable {
        case string, integer, boolean
    }

    public var name: String
    public var summary: String
    public var kind: Kind
    public var isRequired: Bool

    public init(_ name: String, _ kind: Kind = .string, required: Bool = true, summary: String) {
        self.name = name
        self.kind = kind
        isRequired = required
        self.summary = summary
    }
}

/// What a command is, for people (the command bar) and for agents (MCP tools).
public struct CommandDescriptor: Hashable, Codable, Sendable, Identifiable {
    public var id: CommandID
    /// English, title case. The UI translates it through the String Catalog.
    public var title: String
    /// One sentence for agents and help.
    public var summary: String
    /// Other words people type for it.
    public var keywords: [String]
    public var arguments: [CommandArgument]
    /// An SF Symbol name for the command bar.
    public var symbol: String
    /// Shown in the command bar. Commands that only return data, like `tabs.list`, are for agents.
    public var showsInCommandBar: Bool
    /// Offered to agents over MCP. Off for commands that would take over the user's screen or
    /// change who controls the browser, like switching profile or resuming a paused agent.
    public var availableToAgents: Bool
    /// Undoing it is hard or impossible, like closing tabs or clearing history. When a person
    /// asks for it in their own words in ⌘T, Koru shows what will happen and waits for Return.
    public var isDestructive: Bool

    public init(
        _ id: CommandID,
        title: String,
        summary: String,
        keywords: [String] = [],
        arguments: [CommandArgument] = [],
        symbol: String = "command",
        showsInCommandBar: Bool = true,
        availableToAgents: Bool = true,
        isDestructive: Bool = false
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.keywords = keywords
        self.arguments = arguments
        self.symbol = symbol
        self.showsInCommandBar = showsInCommandBar
        self.availableToAgents = availableToAgents
        self.isDestructive = isDestructive
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, keywords, arguments, symbol, showsInCommandBar, availableToAgents, isDestructive
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(CommandID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        summary = try c.decode(String.self, forKey: .summary)
        keywords = try c.decodeIfPresent([String].self, forKey: .keywords) ?? []
        arguments = try c.decodeIfPresent([CommandArgument].self, forKey: .arguments) ?? []
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "command"
        showsInCommandBar = try c.decodeIfPresent(Bool.self, forKey: .showsInCommandBar) ?? true
        availableToAgents = try c.decodeIfPresent(Bool.self, forKey: .availableToAgents) ?? true
        // Older files have no such key: nothing was marked then.
        isDestructive = try c.decodeIfPresent(Bool.self, forKey: .isDestructive) ?? false
    }

    /// The one argument the command bar can fill from a list, like the profile to switch to.
    public var choiceArgument: CommandArgument? {
        let required = arguments.filter(\.isRequired)
        return required.count == 1 ? required[0] : nil
    }
}

public enum CommandValue: Hashable, Codable, Sendable, CustomStringConvertible {
    case string(String)
    case integer(Int)
    case boolean(Bool)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .boolean(b) }
        else if let i = try? c.decode(Int.self) { self = .integer(i) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .integer(let i): try c.encode(i)
        case .boolean(let b): try c.encode(b)
        }
    }

    public var description: String {
        switch self {
        case .string(let s): s
        case .integer(let i): String(i)
        case .boolean(let b): String(b)
        }
    }

    var kind: CommandArgument.Kind {
        switch self {
        case .string: .string
        case .integer: .integer
        case .boolean: .boolean
        }
    }
}

/// A request to run a command, from the command bar, an agent or the command line.
public struct CommandInvocation: Hashable, Codable, Sendable {
    public var id: CommandID
    public var arguments: [String: CommandValue]

    public init(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) {
        self.id = id
        self.arguments = arguments
    }

    /// The command and its arguments in a stable order, like `tabs.close id=…`.
    public var key: String {
        ([id.rawValue] + arguments.keys.sorted().map { "\($0)=\(arguments[$0]!)" }).joined(separator: " ")
    }

    public func string(_ name: String) -> String? {
        if case .string(let s)? = arguments[name] { return s }
        return nil
    }

    public func integer(_ name: String) -> Int? {
        if case .integer(let i)? = arguments[name] { return i }
        return nil
    }

    public func boolean(_ name: String) -> Bool? {
        if case .boolean(let b)? = arguments[name] { return b }
        return nil
    }
}

/// What a command answers. Agents read `text`; data commands put JSON there.
public struct CommandResult: Hashable, Sendable {
    public var text: String
    /// Pictures that go with the text, like `page.screenshot`'s. MCP sends them as image content.
    public var images: [CommandImage]
    public init(_ text: String = "Done.", images: [CommandImage] = []) {
        self.text = text
        self.images = images
    }

    /// Encodes a value as pretty, stable JSON.
    public static func json(_ value: some Encodable) throws -> CommandResult {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return CommandResult(String(decoding: try encoder.encode(value), as: UTF8.self))
    }
}

/// An image a command answers with.
public struct CommandImage: Hashable, Sendable {
    public var data: Data
    /// `image/jpeg` or `image/png`.
    public var mimeType: String
    public init(data: Data, mimeType: String) {
        self.data = data
        self.mimeType = mimeType
    }

    public var fileExtension: String { mimeType == "image/png" ? "png" : "jpg" }
}

public enum CommandError: Error, Equatable, Sendable, CustomStringConvertible {
    case unknownCommand(CommandID)
    case missingArgument(String)
    case wrongType(String, expected: CommandArgument.Kind)
    case unexpectedArgument(String)
    case invalidValue(String, String)
    case unavailable(String)

    public var description: String {
        switch self {
        case .unknownCommand(let id): "Unknown command \(id)."
        case .missingArgument(let name): "Missing argument \"\(name)\"."
        case .wrongType(let name, let kind): "Argument \"\(name)\" must be a \(kind.rawValue)."
        case .unexpectedArgument(let name): "Unknown argument \"\(name)\"."
        case .invalidValue(let name, let value): "\"\(value)\" isn't a valid \(name)."
        case .unavailable(let reason): reason
        }
    }
}

/// One choice for a command's argument, offered in the command bar.
public struct CommandChoice: Hashable, Sendable {
    public var value: CommandValue
    public var title: String
    public var keywords: [String]

    public init(_ value: CommandValue, title: String, keywords: [String] = []) {
        self.value = value
        self.title = title
        self.keywords = keywords
    }
}

/// A ready-to-run line in the command bar.
public struct CommandEntry: Hashable, Sendable, Identifiable {
    public var invocation: CommandInvocation
    public var descriptor: CommandDescriptor
    /// The chosen value's title, for commands with a choice, like a profile name.
    public var choiceTitle: String?
    public var keywords: [String]

    public init(invocation: CommandInvocation, descriptor: CommandDescriptor, choiceTitle: String? = nil, keywords: [String] = []) {
        self.invocation = invocation
        self.descriptor = descriptor
        self.choiceTitle = choiceTitle
        self.keywords = keywords
    }

    public var id: String { invocation.key }
}

/// All commands the app knows. Pure data, so it's tested on Linux.
public struct CommandCatalog: Sendable {
    public private(set) var descriptors: [CommandDescriptor]

    public init(_ descriptors: [CommandDescriptor] = CommandCatalog.builtIn) {
        var seen = Set<CommandID>()
        self.descriptors = descriptors.filter { seen.insert($0.id).inserted }
    }

    public func descriptor(_ id: CommandID) -> CommandDescriptor? { descriptors.first { $0.id == id } }

    /// Checks the invocation against the command's arguments before anything runs.
    public func validate(_ invocation: CommandInvocation) throws -> CommandDescriptor {
        guard let descriptor = descriptor(invocation.id) else { throw CommandError.unknownCommand(invocation.id) }
        let known = Set(descriptor.arguments.map(\.name))
        if let extra = invocation.arguments.keys.sorted().first(where: { !known.contains($0) }) {
            throw CommandError.unexpectedArgument(extra)
        }
        for argument in descriptor.arguments {
            guard let value = invocation.arguments[argument.name] else {
                if argument.isRequired { throw CommandError.missingArgument(argument.name) }
                continue
            }
            if value.kind != argument.kind { throw CommandError.wrongType(argument.name, expected: argument.kind) }
        }
        return descriptor
    }

    /// Lines for the command bar. Commands with one required argument appear once per choice;
    /// those without choices to offer are left out.
    public func entries(choices: (CommandDescriptor) -> [CommandChoice]) -> [CommandEntry] {
        descriptors.filter(\.showsInCommandBar).flatMap { descriptor -> [CommandEntry] in
            if let argument = descriptor.choiceArgument {
                return choices(descriptor).map { choice in
                    CommandEntry(
                        invocation: CommandInvocation(descriptor.id, [argument.name: choice.value]),
                        descriptor: descriptor,
                        choiceTitle: choice.title,
                        keywords: descriptor.keywords + choice.keywords + [choice.title]
                    )
                }
            }
            return [CommandEntry(invocation: CommandInvocation(descriptor.id), descriptor: descriptor, choiceTitle: nil, keywords: descriptor.keywords)]
        }
    }
}

// MARK: - Schemas for agents

/// The JSON Schema of a command's arguments, as MCP tools describe their input.
public struct ArgumentSchema: Codable, Hashable, Sendable {
    public struct Property: Codable, Hashable, Sendable {
        public var type: String
        public var description: String
    }

    public var type = "object"
    public var properties: [String: Property]
    public var required: [String]
    public var additionalProperties = false

    public init(_ descriptor: CommandDescriptor) {
        properties = Dictionary(uniqueKeysWithValues: descriptor.arguments.map {
            ($0.name, Property(type: $0.kind.rawValue, description: $0.summary))
        })
        required = descriptor.arguments.filter(\.isRequired).map(\.name)
    }
}
