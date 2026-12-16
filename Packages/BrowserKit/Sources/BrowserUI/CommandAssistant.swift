import BrowserCore
import FeatureKit
import Foundation
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns a sentence typed in ⌘T into commands with Apple's on-device model, and holds what the
/// command bar shows meanwhile: thinking, a preview to confirm, or why it couldn't.
@MainActor
@Observable
public final class CommandAssistant {
    public enum Phase: Equatable {
        case idle
        case thinking(String)
        /// Waiting for Return.
        case preview(CommandPlan)
        case failed(request: String, message: String)
    }

    public internal(set) var phase: Phase = .idle
    /// Whether Apple's model can answer, read when the command bar opens.
    public private(set) var isModelAvailable = false
    /// Longest wait for an answer. The model usually answers in about a second.
    static let timeout: Duration = .seconds(6)

    @ObservationIgnored private var task: Task<CommandPlan, Error>?
    @ObservationIgnored private var planner: AnyObject?

    public init() {}

    public var isActive: Bool { phase != .idle }

    /// The sentence being worked on, while there is one.
    public var request: String? {
        switch phase {
        case .idle: nil
        case .thinking(let request), .failed(let request, _): request
        case .preview(let plan): plan.request
        }
    }

    func refreshAvailability() { isModelAvailable = OnDeviceModel.isAvailable }

    /// Gets the model ready while the person is still typing, so the answer comes sooner.
    func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), planner == nil {
            let planner = OnDevicePlanner()
            planner.prewarm()
            self.planner = planner
        }
        #endif
    }

    /// Asks the model for a plan, checks it and returns it. Throws `CancellationError` when the
    /// person types again or presses Esc, and `CommandIntentError` when it can't be done.
    func plan(_ request: String, context: Context) async throws -> CommandPlan {
        task?.cancel()
        phase = .thinking(request)
        let work = Task { [weak self] () async throws -> CommandPlan in
            guard let self else { throw CancellationError() }
            let draft = try await self.draft(request, context: context)
            return try CommandPlan.make(from: draft, request: request,
                                        menu: .init(catalog: context.catalog, offered: Set(context.candidates.map(\.id))), tabs: context.tabs,
                                        current: context.current, choices: context.choices)
        }
        task = work
        let timer = Task {
            try await Task.sleep(for: Self.timeout)
            work.cancel()
        }
        defer { timer.cancel() }
        do {
            let plan = try await work.value
            guard task == work else { throw CancellationError() }
            return plan
        } catch {
            // A newer request took over: leave its phase alone.
            if task == work { task = nil }
            throw error
        }
    }

    private func draft(_ request: String, context: Context) async throws -> CommandPlanDraft {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let planner = (planner as? OnDevicePlanner) ?? OnDevicePlanner()
            self.planner = nil
            let prompt = CommandIntent.prompt(for: request, candidates: context.candidates, choices: context.choices)
            return try await planner.draft(prompt: prompt, commandIDs: context.candidates.map(\.id.rawValue))
        }
        #endif
        throw CommandError.unavailable(String(localized: "Needs macOS 26 or later."))
    }

    func show(_ plan: CommandPlan) { phase = .preview(plan) }

    func fail(_ request: String, _ error: Error) {
        phase = .failed(request: request, message: Self.message(for: error))
    }

    /// Back to the list: stops a request that's still thinking.
    public func cancel() {
        task?.cancel()
        task = nil
        phase = .idle
    }

    static func message(for error: Error) -> String {
        switch error {
        case CommandIntentError.nothingToDo:
            String(localized: "Koru can't do that yet. Press Esc to search for it instead.")
        case CommandIntentError.noMatchingTabs(let words):
            if words.isEmpty { String(localized: "No tab is open.") } else { String(localized: "No open tab matches “\(words)”.") }
        case CommandIntentError.incomplete(let title):
            String(localized: "\(String(localized: String.LocalizationValue(title))) needs more details. Try saying which one.")
        case is CancellationError:
            String(localized: "That took too long. Try a shorter sentence.")
        default:
            String(localized: "Apple Intelligence couldn't answer. Try again.")
        }
    }

    /// What the model may use for one request.
    struct Context: Sendable {
        var catalog: CommandCatalog
        var candidates: [CommandDescriptor]
        var tabs: [Tab]
        var current: Tab.ID?
        var choices: @Sendable (CommandDescriptor) -> [CommandChoice]
    }
}

#if canImport(FoundationModels)
/// One session with the on-device model. A new one for each request, so earlier requests
/// don't fill its small context.
@available(macOS 26.0, *)
@MainActor
final class OnDevicePlanner {
    private let session = LanguageModelSession(instructions: CommandIntent.instructions)

    func prewarm() { session.prewarm(promptPrefix: nil) }

    func draft(prompt: String, commandIDs: [String]) async throws -> CommandPlanDraft {
        let options = GenerationOptions(sampling: .greedy, temperature: nil, maximumResponseTokens: 400)
        let response = try await session.respond(to: prompt, schema: try Self.schema(commandIDs: commandIDs),
                                                 includeSchemaInPrompt: true, options: options)
        try Task.checkCancellation()
        return try CommandPlanDraft.decode(json: response.content.jsonString)
    }

    /// The answer's shape. `command` can only be one of the offered ids, or "none".
    static func schema(commandIDs: [String]) throws -> GenerationSchema {
        let command = DynamicGenerationSchema(name: "CommandID", description: "A command from the list, or none.", anyOf: commandIDs + ["none"])
        let argument = DynamicGenerationSchema(name: "Argument", description: "One argument of the command.", properties: [
            .init(name: "name", schema: DynamicGenerationSchema(type: String.self)),
            .init(name: "value", schema: DynamicGenerationSchema(type: String.self)),
        ])
        let step = DynamicGenerationSchema(name: "Step", description: "One command to run.", properties: [
            .init(name: "command", schema: DynamicGenerationSchema(referenceTo: "CommandID")),
            .init(name: "tabs", description: "For [tabs] commands: words that pick the tabs, all, or empty for the current tab.",
                  schema: DynamicGenerationSchema(type: String.self), isOptional: true),
            .init(name: "arguments", schema: DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(referenceTo: "Argument"), maximumElements: 4),
                  isOptional: true),
        ])
        let plan = DynamicGenerationSchema(name: "Plan", description: "What to do.", properties: [
            .init(name: "steps", schema: DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(referenceTo: "Step"), minimumElements: 1, maximumElements: 6)),
            .init(name: "summary", description: "One short sentence in the request's language.", schema: DynamicGenerationSchema(type: String.self)),
        ])
        return try GenerationSchema(root: plan, dependencies: [step, argument, command])
    }
}
#endif
