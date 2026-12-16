import BrowserCore
import FeatureKit
import Foundation
#if canImport(FoundationModels)
import FoundationModels

/// Runs the assistant's plans on Apple's on-device model. Each step gets a fresh session, so the
/// small context window only ever holds what that step needs. Follow-up questions keep theirs.
@available(macOS 26.0, *)
@MainActor
final class AssistantEngine {
    typealias Report = @MainActor (AssistantUpdate) -> Void

    /// A conversation about one page, for follow-up questions.
    private struct Conversation {
        let session: LanguageModelSession
        let tabID: UUID
        let url: URL?
        var sentPassages: Set<String>
    }

    private var conversation: Conversation?
    private var warmed = false

    private static let options = GenerationOptions(temperature: 0.3)

    /// Answers `task` about `text`. `remember` keeps the conversation for follow-ups (the user's, not agents').
    func run(_ task: AssistantTask, text: String, content: PageContent, answerLanguage: String, remember: Bool,
             report: @escaping Report) async throws -> String {
        switch task {
        case .summarize:
            return try await summarize(text, title: content.title, language: answerLanguage, report: report)
        case .translate(let language):
            return try await translate(text, to: language, report: report)
        case .ask(let question):
            return try await ask(question, text: text, content: content, language: answerLanguage, remember: remember, report: report)
        }
    }

    func forgetConversation() { conversation = nil }

    // MARK: Summarize

    private func summarize(_ text: String, title: String, language: String, report: @escaping Report) async throws -> String {
        let instructions = AssistantPrompts.summaryInstructions(answerLanguage: language)
        let chunks = PageChunker.chunks(of: text, maxTokens: AssistantLimits.summaryChunkTokens)
        if chunks.count == 1 {
            return try await stream(instructions, AssistantPrompts.summaryPrompt(chunks[0], title: title, fromNotes: false), report: report)
        }
        let parts = Array(chunks.prefix(AssistantLimits.maxSummaryParts))
        if parts.count < chunks.count {
            report(.footnote(String(localized: "Summarized the first \(parts.count) of \(chunks.count) parts of this long page.")))
        }
        var notes: [String] = []
        for (index, chunk) in parts.enumerated() {
            report(.status(String(localized: "Reading part \(index + 1) of \(parts.count)"), progress: Double(index) / Double(parts.count + 1)))
            notes.append(try await notesFitting(chunk, title: title, part: index + 1, of: parts.count, instructions: instructions))
        }
        // Notes of a very long page may not fit one step: combine them in rounds until they do.
        while notes.count > 1, TokenEstimate.tokens(in: notes.joined(separator: "\n")) > AssistantLimits.combineTokens {
            report(.status(String(localized: "Putting it together…"), progress: Double(parts.count) / Double(parts.count + 1)))
            let groups = PageChunker.groups(of: notes, maxTokens: AssistantLimits.combineTokens)
            guard groups.count < notes.count else { break }
            var combined: [String] = []
            for (index, group) in groups.enumerated() {
                let prompt = AssistantPrompts.notesPrompt(group.joined(separator: "\n"), title: title, part: index + 1, of: groups.count)
                combined.append(try await respond(instructions, prompt))
            }
            notes = combined
        }
        report(.status(String(localized: "Writing the summary…"), progress: 1))
        return try await stream(instructions, AssistantPrompts.summaryPrompt(notes.joined(separator: "\n"), title: title, fromNotes: true),
                                report: report)
    }

    /// Notes for one part. If the estimate was off and the part overflows the window, it's halved once.
    private func notesFitting(_ chunk: String, title: String, part: Int, of parts: Int, instructions: String) async throws -> String {
        do {
            return try await respond(instructions, AssistantPrompts.notesPrompt(chunk, title: title, part: part, of: parts))
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            var notes: [String] = []
            for half in PageChunker.chunks(of: chunk, maxTokens: AssistantLimits.summaryChunkTokens / 2) {
                notes.append(try await respond(instructions, AssistantPrompts.notesPrompt(half, title: title, part: part, of: parts)))
            }
            return notes.joined(separator: "\n")
        }
    }

    // MARK: Translate

    private func translate(_ text: String, to language: String, report: @escaping Report) async throws -> String {
        let chunks = PageChunker.chunks(of: text, maxTokens: AssistantLimits.translateChunkTokens)
        let parts = Array(chunks.prefix(AssistantLimits.maxTranslateParts))
        if parts.count < chunks.count {
            report(.footnote(String(localized: "Translated the first \(parts.count) of \(chunks.count) parts of this long page.")))
        }
        let instructions = AssistantPrompts.translationInstructions(to: language)
        var done: [String] = []
        for chunk in parts {
            let session = LanguageModelSession(instructions: instructions)
            let previous = done
            let part = try await stream(session, AssistantPrompts.translationPrompt(chunk)) { partial in
                report(.text((previous + [partial]).joined(separator: "\n\n")))
            }
            done.append(part)
        }
        return done.joined(separator: "\n\n")
    }

    // MARK: Ask

    private func ask(_ question: String, text: String, content: PageContent, language: String, remember: Bool,
                     report: @escaping Report) async throws -> String {
        let onText: @MainActor (String) -> Void = { report(.text($0)) }
        if remember, var conversation, conversation.tabID == content.tabID, conversation.url == content.url {
            // A follow-up: send only the passages the model hasn't seen yet.
            let passages = PassageRanker.relevant(text, to: question, maxTokens: AssistantLimits.askTokens / 2)
                .filter { !conversation.sentPassages.contains($0) }
            do {
                let answer = try await stream(conversation.session, AssistantPrompts.followUpPrompt(question, newPassages: passages), onText: onText)
                conversation.sentPassages.formUnion(passages)
                self.conversation = conversation
                return answer
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                // The conversation filled the window: start a new one with this question.
                self.conversation = nil
            }
        }
        report(.status(String(localized: "Reading the page…"), progress: nil))
        let passages = PassageRanker.relevant(text, to: question)
        let session = LanguageModelSession(instructions: AssistantPrompts.askInstructions(answerLanguage: language))
        let answer = try await stream(session, AssistantPrompts.askPrompt(question, title: content.title, passages: passages), onText: onText)
        conversation = remember ? Conversation(session: session, tabID: content.tabID, url: content.url, sentPassages: Set(passages)) : nil
        return answer
    }

    // MARK: The model

    private func respond(_ instructions: String, _ prompt: String) async throws -> String {
        let session = makeSession(instructions)
        let response = try await session.respond(to: prompt, options: Self.options)
        return AssistantText.clean(response.content)
    }

    private func stream(_ instructions: String, _ prompt: String, report: @escaping Report) async throws -> String {
        try await stream(makeSession(instructions), prompt) { report(.text($0)) }
    }

    private func stream(_ session: LanguageModelSession, _ prompt: String, onText: @MainActor (String) -> Void) async throws -> String {
        var latest = ""
        for try await snapshot in session.streamResponse(to: prompt, options: Self.options) {
            try Task.checkCancellation()
            latest = AssistantText.clean(snapshot.content)
            onText(latest)
        }
        return latest.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func makeSession(_ instructions: String) -> LanguageModelSession {
        let session = LanguageModelSession(instructions: instructions)
        if !warmed {
            session.prewarm()
            warmed = true
        }
        return session
    }

    /// A sentence for the card or for agents.
    static func message(for error: Error) -> String {
        guard let error = error as? LanguageModelSession.GenerationError else { return error.localizedDescription }
        switch error {
        case .guardrailViolation:
            return String(localized: "Apple Intelligence declined to work with this page.")
        case .unsupportedLanguageOrLocale:
            return String(localized: "Apple Intelligence doesn't support this language yet.")
        case .exceededContextWindowSize:
            return String(localized: "This is too long for the on-device model.")
        case .assetsUnavailable:
            return String(localized: "Apple Intelligence is getting ready. Try again in a few minutes.")
        case .rateLimited:
            return String(localized: "Apple Intelligence is busy. Try again in a moment.")
        default:
            return String(localized: "Apple Intelligence couldn't answer. Try again.")
        }
    }
}
#endif
