import AppKit
import BrowserCore
import FeatureKit
import Foundation
import NaturalLanguage
import WebKit

/// Summarize, translate and ask about pages with Apple's on-device model (Apple Intelligence).
/// Free, private and offline: the model ships with macOS, runs on the Mac's Neural Engine, and
/// nothing is sent anywhere. It runs only when asked; at rest it costs nothing. On Macs that can't
/// run it, its commands leave ⌘T and Settings says why.
@MainActor
public final class PageAssistantFeature: BrowserFeature {
    public static let featureID = "page-assistant"
    public let id = PageAssistantFeature.featureID
    public let displayName = String(localized: "On-device AI")
    public let isEnabledByDefault = true
    public let commands = PageAssistantCommands.descriptors
    /// Kept, not derived each time: ⌘T asks it for every entry.
    public let commandIDs = Set(PageAssistantCommands.descriptors.map(\.id))

    public var summary: String {
        let about = String(localized: "Summarize, translate and ask about pages with Apple Intelligence. It runs on this Mac: nothing is sent anywhere.")
        guard let reason = availability.reason else { return about }
        return about + " " + reason
    }

    private weak var host: (any FeatureHost)?
    /// The card on screen, if any.
    private var card: FeatureCard?
    /// The answer being written for the card.
    private var work: Task<String, Error>?
    /// What the card is doing, for `ai.status`.
    private var currentTask: AssistantTask?
    /// An `AssistantEngine` on macOS 26; the type itself needs macOS 26.
    private var engineObject: AnyObject?
    /// Checking the model is cheap but ⌘T asks on every keystroke: remember it for a few seconds.
    private var availabilityCache: (value: OnDeviceModel.Availability, reason: String?, checked: Date)?

    public init() {}

    public func attach(to host: any FeatureHost) { self.host = host }

    public func install(in content: FeaturePageContent) {}

    public func showsInCommandBar(_ id: CommandID) -> Bool {
        guard isOn, availability.value == .available else { return false }
        switch id {
        case .aiStop: return card?.phase.isRunning == true
        case .aiCopy: return !(card?.text.isEmpty ?? true)
        case .aiClose: return card != nil
        case .aiStatus: return false
        default: return true
        }
    }

    // MARK: Commands

    public func run(_ invocation: CommandInvocation) async throws -> CommandResult {
        try await run(invocation, from: .user)
    }

    public func run(_ invocation: CommandInvocation, from source: CommandSource) async throws -> CommandResult {
        switch invocation.id {
        case .aiStatus:
            return try .json(status)
        case .aiStop:
            guard let work, card?.phase.isRunning == true else { throw CommandError.unavailable("Nothing is being written.") }
            work.cancel()
            return CommandResult("Stopped.")
        case .aiCopy:
            guard let text = card?.text, !text.isEmpty else { throw CommandError.unavailable("There's no answer to copy.") }
            copy(text)
            return CommandResult("Copied.")
        case .aiClose:
            close()
            return CommandResult("Closed.")
        default:
            break
        }
        guard isOn else {
            throw CommandError.unavailable("On-device AI is off. Turn it on in Settings › Features, or with features.toggle feature=\(Self.featureID).")
        }
        // Checked afresh, not from the cache: this is when it matters.
        availabilityCache = nil
        if let reason = availability.reason { throw CommandError.unavailable(reason) }
        guard let host else { throw CommandError.unavailable("On-device AI isn't ready.") }

        if invocation.id == .aiAsk, (invocation.string("question") ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard !source.isAgent else { throw CommandError.missingArgument("question") }
            compose(tabID: invocation.string("id"))
            return CommandResult("Type a question in the card over the page.")
        }
        let content = try await host.pageContent(for: source, tabID: invocation.string("id"))
        let useSelection = content.selection.count >= AssistantLimits.minimumCharacters
        let text = useSelection ? content.selection : content.text
        guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= AssistantLimits.minimumCharacters else {
            throw CommandError.unavailable("This page has no text to read.")
        }
        let task = try assistantTask(for: invocation, content: content, text: text)

        if source.isAgent {
            // Agents get the answer, with no card over the user's page.
            do {
                return CommandResult(try await engineRun(task, text: text, content: content, remember: false) { _ in })
            } catch {
                throw CommandError.unavailable(Self.message(for: error))
            }
        }
        return CommandResult(await show(task, text: text, content: content, fromSelection: useSelection))
    }

    // MARK: The card

    /// Shows the card and writes the answer into it. Answers with the final text, or what went wrong.
    private func show(_ task: AssistantTask, text: String, content: PageContent, fromSelection: Bool) async -> String {
        work?.cancel()
        let card = prepareCard(for: task, content: content, fromSelection: fromSelection)
        currentTask = task
        let work = Task { @MainActor [weak self, weak card] () throws -> String in
            guard let self else { throw CancellationError() }
            return try await self.engineRun(task, text: text, content: content, remember: true) { event in
                guard let card else { return }
                switch event {
                case .status(let status, let progress):
                    card.status = status
                    card.progress = progress
                case .text(let text):
                    card.setText(text)
                case .footnote(let note):
                    card.footnote = note
                }
            }
        }
        self.work = work
        do {
            let answer = try await work.value
            // A newer request took over this card (a follow-up) or replaced it.
            guard self.work == work, self.card === card else { return answer }
            card.setText(answer)
            card.phase = .done
            return answer
        } catch {
            guard self.work == work, self.card === card else { return "Replaced by a newer request." }
            if error is CancellationError || Task.isCancelled || work.isCancelled {
                card.footnote = String(localized: "Stopped.")
                card.phase = card.text.isEmpty ? .failed(String(localized: "Stopped.")) : .done
                return card.text.isEmpty ? "Stopped." : card.text
            }
            let message = Self.message(for: error)
            card.phase = .failed(message)
            return message
        }
    }

    /// A card for this task, or the card already on screen for a follow-up on the same tab.
    private func prepareCard(for task: AssistantTask, content: PageContent, fromSelection: Bool) -> FeatureCard {
        let title: String
        let symbol: String
        switch task {
        case .summarize:
            title = fromSelection ? String(localized: "Summary of the Selection") : String(localized: "Summary")
            symbol = "sparkles"
        case .translate(let language):
            title = String(localized: "Translation to \(Self.displayName(of: language))")
            symbol = "translate"
        case .ask(let question):
            title = question
            symbol = "text.bubble"
        }
        if case .ask = task, let card, card.tabID == content.tabID, card.inputPrompt != nil {
            card.reset(title: title)
            card.symbol = symbol
            return card
        }
        let site = content.url?.host() ?? content.title
        let card = FeatureCard(
            title: title,
            subtitle: fromSelection ? String(localized: "Selection · \(site)") : site,
            symbol: symbol,
            badge: String(localized: "On This Mac")
        )
        card.tabID = content.tabID
        if case .translate = task {
            card.inputPrompt = nil
        } else {
            card.inputPrompt = String(localized: "Ask a follow-up")
        }
        wire(card, tabID: content.tabID)
        replaceCard(with: card)
        return card
    }

    /// "Ask About This Page…" without a question: the card opens with a field and a few starters.
    private func compose(tabID: String?) {
        let card = FeatureCard(
            title: String(localized: "Ask About This Page"),
            subtitle: host?.currentURL?.host() ?? "",
            symbol: "text.bubble",
            badge: String(localized: "On This Mac")
        )
        card.phase = .composing
        card.inputPrompt = String(localized: "Ask anything about this page")
        wire(card, tabID: nil, tabArgument: tabID)
        replaceCard(with: card)
    }

    private func wire(_ card: FeatureCard, tabID: UUID?, tabArgument: String? = nil) {
        let tab = tabArgument ?? tabID?.uuidString
        card.onSubmit = { [weak self] question in
            var arguments: [String: CommandValue] = ["question": .string(question)]
            if let tab { arguments["id"] = .string(tab) }
            Task { @MainActor in _ = try? await self?.run(CommandInvocation(.aiAsk, arguments), from: .user) }
        }
        card.onStop = { [weak self] in self?.work?.cancel() }
        card.onCopy = { [weak self, weak card] in
            if let text = card?.text { self?.copy(text) }
        }
        card.onClose = { [weak self] in self?.close() }
    }

    private func replaceCard(with card: FeatureCard) {
        work?.cancel()
        work = nil
        if let old = self.card, old !== card { host?.dismiss(old) }
        self.card = card
        host?.present(card)
    }

    private func close() {
        work?.cancel()
        work = nil
        currentTask = nil
        if let card { host?.dismiss(card) }
        card = nil
        // The next question starts a new conversation.
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { (engineObject as? AssistantEngine)?.forgetConversation() }
        #endif
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        host?.showConfirmation(String(localized: "Answer Copied"), symbol: "doc.on.doc.fill")
    }

    // MARK: Running the model

    private func engineRun(_ task: AssistantTask, text: String, content: PageContent, remember: Bool,
                           report: @escaping @MainActor (AssistantUpdate) -> Void) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let engine = (engineObject as? AssistantEngine) ?? AssistantEngine()
            engineObject = engine
            let input = AssistantInput(text: text, content: content, answerLanguage: Self.userLanguage, remember: remember)
            return try await engine.run(task, on: input, report: report)
        }
        #endif
        throw CommandError.unavailable(OnDeviceModel.unavailableReason ?? "Needs macOS 26 or later with Apple Intelligence.")
    }

    private static func message(for error: Error) -> String {
        if let error = error as? CommandError { return error.description }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) { return AssistantEngine.message(for: error) }
        #endif
        return error.localizedDescription
    }

    // MARK: Languages

    /// The task, with the translation's language worked out: the one asked for, else the user's,
    /// else English when the page is already in the user's language.
    private func assistantTask(for invocation: CommandInvocation, content: PageContent, text: String) throws -> AssistantTask {
        switch invocation.id {
        case .aiSummarize:
            return .summarize
        case .aiAsk:
            return .ask(question: (invocation.string("question") ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            if let asked = invocation.string("language")?.trimmingCharacters(in: .whitespaces), !asked.isEmpty {
                guard Locale(identifier: "en_US").localizedString(forLanguageCode: Self.base(asked)) != nil else {
                    throw CommandError.invalidValue("language", asked)
                }
                return .translate(language: asked)
            }
            let user = Self.userLanguage
            let page = Self.base(content.language ?? Self.detectLanguage(of: text) ?? "")
            if page != user { return .translate(language: user) }
            guard user != "en" else {
                throw CommandError.unavailable("This page is already in English. Choose a language, like ai.translate language=es.")
            }
            return .translate(language: "en")
        }
    }

    /// The user's first preferred language, like `es`.
    static var userLanguage: String {
        Locale.preferredLanguages.first.map(base) ?? "en"
    }

    /// `pt-BR` → `pt`.
    static func base(_ code: String) -> String {
        Locale(identifier: code).language.languageCode?.identifier ?? code.lowercased()
    }

    static func detectLanguage(of text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(2_000)))
        return recognizer.dominantLanguage?.rawValue
    }

    static func displayName(of code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }

    // MARK: State

    private var isOn: Bool { host?.isEnabled(featureID: Self.featureID) ?? false }

    private var availability: (value: OnDeviceModel.Availability, reason: String?) {
        if let cache = availabilityCache, Date().timeIntervalSince(cache.checked) < 10 { return (cache.value, cache.reason) }
        let value = OnDeviceModel.availability
        let reason = OnDeviceModel.unavailableReason
        availabilityCache = (value, reason, Date())
        return (value, reason)
    }

    private var status: AssistantStatus {
        let kind: String? = switch currentTask {
        case .summarize: "summarize"
        case .translate: "translate"
        case .ask: "ask"
        case nil: nil
        }
        return AssistantStatus(
            availability: availability.value.rawValue, isEnabled: isOn, reason: availability.reason,
            task: card == nil ? nil : kind, isRunning: card?.phase.isRunning == true,
            answer: card?.text.isEmpty == false ? card?.text : nil
        )
    }
}

/// What the engine reads: the text (the page or the selection), the page it's from, the user's
/// language, and whether to keep the conversation for follow-ups (the user's, not agents').
struct AssistantInput {
    var text: String
    var content: PageContent
    var answerLanguage: String
    var remember: Bool
}

/// What the engine tells the card while it works.
enum AssistantUpdate {
    /// What's happening before the first word, and how far along, from 0 to 1.
    case status(String, progress: Double?)
    /// The answer so far, cleaned for display.
    case text(String)
    /// A note that goes under the answer.
    case footnote(String)
}
