import Foundation

/// What the on-device model answers for a sentence, before Koru checks it. It names commands
/// and describes tabs in words; `CommandPlan.make` turns that into invocations Koru can run.
public struct CommandPlanDraft: Codable, Equatable, Sendable {
    public struct Argument: Codable, Equatable, Sendable {
        public var name: String
        public var value: String
        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    public struct Step: Codable, Equatable, Sendable {
        public var command: String
        /// Words that pick the tabs, "all", or empty for the current tab.
        public var tabs: String?
        public var arguments: [Argument]
        public init(command: String, tabs: String? = nil, arguments: [Argument] = []) {
            self.command = command
            self.tabs = tabs
            self.arguments = arguments
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            command = try c.decode(String.self, forKey: .command)
            tabs = try c.decodeIfPresent(String.self, forKey: .tabs)
            arguments = try c.decodeIfPresent([Argument].self, forKey: .arguments) ?? []
        }
    }

    public var steps: [Step]
    public var summary: String

    public init(steps: [Step], summary: String = "") {
        self.steps = steps
        self.summary = summary
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = try c.decodeIfPresent([Step].self, forKey: .steps) ?? []
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
    }

    /// Reads the model's JSON answer.
    public static func decode(json: String) throws -> CommandPlanDraft {
        try JSONDecoder().decode(CommandPlanDraft.self, from: Data(json.utf8))
    }
}

/// Why a sentence can't become commands. The UI words these for people.
public enum CommandIntentError: Error, Equatable, Sendable, CustomStringConvertible {
    /// No listed command does what was asked.
    case nothingToDo
    /// The words picked no open tab.
    case noMatchingTabs(String)
    /// The command needs something the sentence didn't give, like which profile.
    case incomplete(String)

    public var description: String {
        switch self {
        case .nothingToDo: "Koru can't do that yet."
        case .noMatchingTabs(let words): "No open tab matches \"\(words)\"."
        case .incomplete(let title): "\(title) needs more details."
        }
    }
}

/// Checked commands for a sentence, ready to show and run.
public struct CommandPlan: Equatable, Sendable {
    public struct Step: Equatable, Sendable, Identifiable {
        public var invocation: CommandInvocation
        public var descriptor: CommandDescriptor
        /// The tab it acts on, to show in the preview.
        public var tab: Tab?

        public var id: String { invocation.key }
    }

    /// What the person typed.
    public var request: String
    public var steps: [Step]
    /// One sentence from the model, in the person's language. May be empty.
    public var summary: String

    public init(request: String, steps: [Step], summary: String) {
        self.request = request
        self.steps = steps
        self.summary = summary
    }

    /// Shown first and run only on Return: more than one step, or one that can't be undone.
    public var needsPreview: Bool {
        steps.count > 1 || steps.contains { $0.descriptor.isDestructive }
    }

    /// The tabs a plan closes, when that's all it does: the preview and the toast say "Close 4 tabs".
    public var closedTabCount: Int? {
        steps.allSatisfy({ $0.invocation.id == .tabsClose }) && !steps.isEmpty ? steps.count : nil
    }

    /// The commands a request may use: the catalog, and the ones the model was shown (it may pick no other).
    public struct Menu: Sendable {
        public var catalog: CommandCatalog
        public var offered: Set<CommandID>
        public init(catalog: CommandCatalog, offered: Set<CommandID>) {
            self.catalog = catalog
            self.offered = offered
        }
    }

    /// Turns the model's answer into commands Koru can run, or says why it can't.
    /// - Parameters:
    ///   - menu: the catalog and the commands the model was shown.
    ///   - tabs: the open tabs of the profile, for steps that act on tabs.
    ///   - choices: the command bar's choices, so "Work" becomes the Work profile's id.
    public static func make(
        from draft: CommandPlanDraft, request: String, menu: Menu,
        tabs: [Tab], current: Tab.ID?, choices: (CommandDescriptor) -> [CommandChoice] = { _ in [] }
    ) throws -> CommandPlan {
        var steps: [Step] = []
        for draftStep in draft.steps {
            let id = CommandID(rawValue: draftStep.command.trimmingCharacters(in: .whitespaces))
            guard menu.offered.contains(id), let descriptor = menu.catalog.descriptor(id), CommandIntent.isOffered(descriptor) else { continue }
            let arguments = values(draftStep.arguments, for: descriptor, choices: choices(descriptor))
            for target in try targets(of: draftStep, descriptor: descriptor, tabs: tabs, current: current) {
                var invocation = CommandInvocation(id, arguments)
                if let tab = target { invocation.arguments["id"] = .string(tab.id.uuidString) }
                do { _ = try menu.catalog.validate(invocation) } catch { throw CommandIntentError.incomplete(descriptor.title) }
                let step = Step(invocation: invocation, descriptor: descriptor, tab: target ?? current.flatMap { currentID in tabs.first { $0.id == currentID } })
                if !steps.contains(where: { $0.invocation == step.invocation }) { steps.append(step) }
            }
        }
        guard !steps.isEmpty else { throw CommandIntentError.nothingToDo }
        return CommandPlan(request: request, steps: steps, summary: draft.summary.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The tabs a step acts on: nil inside means the current tab. One entry for other commands.
    private static func targets(of step: CommandPlanDraft.Step, descriptor: CommandDescriptor, tabs: [Tab], current: Tab.ID?) throws -> [Tab?] {
        guard CommandIntent.tabCommands.contains(descriptor.id) else { return [nil] }
        let words = (step.tabs ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if TabQuery.meansCurrentTab(words) {
            guard current != nil else { throw CommandIntentError.noMatchingTabs(words) }
            return [nil]
        }
        var matches = TabQuery.matches(words, in: tabs)
        guard !matches.isEmpty else { throw CommandIntentError.noMatchingTabs(words) }
        // Switching or splitting needs one tab: the one used last.
        if descriptor.id != .tabsClose {
            matches = [matches.max { $0.lastActiveAt < $1.lastActiveAt }].compactMap { $0 }
        }
        return matches
    }

    /// The model's name and value pairs as typed values, keeping only arguments the command has.
    static func values(_ arguments: [CommandPlanDraft.Argument], for descriptor: CommandDescriptor,
                       choices: [CommandChoice]) -> [String: CommandValue] {
        var result: [String: CommandValue] = [:]
        for argument in arguments {
            guard let declared = descriptor.arguments.first(where: { $0.name == argument.name }) else { continue }
            if CommandIntent.tabCommands.contains(descriptor.id), declared.name == "id" { continue }
            let raw = argument.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }
            if declared.name == descriptor.choiceArgument?.name,
               let choice = choices.first(where: { CommandIntent.fold($0.title) == CommandIntent.fold(raw) }) {
                result[declared.name] = choice.value
                continue
            }
            if let value = CommandValue(parsing: raw, as: declared.kind) { result[declared.name] = value }
        }
        return result
    }
}

extension CommandValue {
    /// A value typed as text, read as the kind an argument needs. Nil when it isn't one.
    public init?(parsing raw: String, as kind: CommandArgument.Kind) {
        switch kind {
        case .string:
            self = .string(raw)
        case .integer:
            guard let number = Int(raw) else { return nil }
            self = .integer(number)
        case .boolean:
            switch CommandIntent.fold(raw) {
            case "true", "yes", "on", "si", "1": self = .boolean(true)
            case "false", "no", "off", "0": self = .boolean(false)
            default: return nil
            }
        }
    }
}

/// Finds open tabs from words like "youtube" or "swift docs", for commands said in a sentence.
public enum TabQuery {
    static let everyTab: Set<String> = ["all", "every", "everything", "todas", "todos", "todo"]
    static let currentTab: Set<String> = ["this", "current", "esta", "este", "actual"]
    /// Words that say nothing about which tabs.
    static let filler: Set<String> = [
        "tab", "tabs", "pestana", "pestanas", "page", "pages", "pagina", "paginas", "the", "of", "on", "from",
        "de", "del", "la", "las", "el", "los", "en", "site", "sitio", "open", "abiertas", "abiertos",  // english-check: ignore
    ]

    /// Empty, or words like "this tab": the current tab.
    public static func meansCurrentTab(_ words: String) -> Bool {
        let meaningful = CommandIntent.words(words).filter { !filler.contains($0) }
        return meaningful.isEmpty || meaningful.allSatisfy(currentTab.contains)
    }

    /// Tabs whose site or title has every meaningful word, in sidebar order. "all" gives every tab.
    public static func matches(_ words: String, in tabs: [Tab]) -> [Tab] {
        let all = CommandIntent.words(words).filter { !filler.contains($0) }
        if !all.isEmpty, all.allSatisfy(everyTab.contains) { return tabs }
        let terms = all.filter { !everyTab.contains($0) }
        guard !terms.isEmpty else { return [] }
        return tabs.filter { tab in
            let host = CommandIntent.fold(tab.url?.host ?? "")
            let title = CommandIntent.fold(tab.displayTitle)
            return terms.allSatisfy { host.contains($0) || title.contains($0) }
        }
    }
}
