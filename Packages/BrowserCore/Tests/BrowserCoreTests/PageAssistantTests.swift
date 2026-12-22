import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageAssistantTests {
    /// A long page: `count` paragraphs of about 60 tokens each, numbered so order can be checked.
    private func page(paragraphs count: Int) -> String {
        (1...count).map { "Paragraph \($0). " + String(repeating: "Lorem ipsum dolor sit amet, consectetur adipiscing. ", count: 4) }
            .joined(separator: "\n\n")
    }

    @Test func tokenEstimateErrsHigh() {
        #expect(TokenEstimate.tokens(in: "") == 0)
        // English is about four characters a token; the estimate is never lower than that.
        let english = String(repeating: "word ", count: 100)
        #expect(TokenEstimate.tokens(in: english) >= 125)
        // Japanese is about a token a character.
        #expect(TokenEstimate.tokens(in: "日本語のテキスト") == 8)
    }

    @Test func paragraphsDropEmptyLinesAndCollapseSpaces() {
        let text = "  Hello   world  \n\n\n•\nSecond   line here\n"
        #expect(PageChunker.paragraphs(of: text) == ["Hello world", "Second line here"])
    }

    @Test func shortPageIsOneChunk() {
        let chunks = PageChunker.chunks(of: "A short page.\nWith two lines.", maxTokens: 500)
        #expect(chunks == ["A short page.\nWith two lines."])
    }

    @Test func longPageChunksFitAndKeepOrder() {
        let text = page(paragraphs: 120)
        let chunks = PageChunker.chunks(of: text, maxTokens: AssistantLimits.summaryChunkTokens)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { TokenEstimate.tokens(in: $0) <= AssistantLimits.summaryChunkTokens })
        // Nothing is lost and the order stays.
        let joined = chunks.joined(separator: "\n")
        #expect(joined == PageChunker.paragraphs(of: text).joined(separator: "\n"))
    }

    @Test func aParagraphTooLongIsSplitAtSentences() {
        let paragraph = (1...200).map { "Sentence number \($0) is here." }.joined(separator: " ")
        let chunks = PageChunker.chunks(of: paragraph, maxTokens: 300)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { TokenEstimate.tokens(in: $0) <= 300 })
        #expect(chunks.allSatisfy { $0.hasSuffix(".") })
    }

    @Test func aSentenceTooLongIsSplitAtWords() {
        let sentence = Array(repeating: "word", count: 2_000).joined(separator: " ")
        let chunks = PageChunker.chunks(of: sentence, maxTokens: 200)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { TokenEstimate.tokens(in: $0) <= 200 })
    }

    @Test func sentencesSplitAfterPunctuationAndSpace() {
        #expect(PageChunker.splitSentences("One. Two? Three! v1.2 stays") == ["One.", "Two?", "Three!", "v1.2 stays"])
    }

    @Test func notesAreGroupedToFit() {
        let notes = Array(repeating: String(repeating: "note ", count: 100), count: 30)
        let groups = PageChunker.groups(of: notes, maxTokens: 1_000)
        #expect(groups.count > 1)
        #expect(groups.flatMap { $0 }.count == notes.count)
    }

    @Test func passagesThatAnswerTheQuestionAreChosen() {
        var paragraphs = (1...200).map { "Filler paragraph \($0) about weather, gardens and nothing in particular at all." }
        paragraphs[150] = "The battery lasts eighteen hours on a single charge, says the manufacturer."
        let text = paragraphs.joined(separator: "\n")
        let chosen = PassageRanker.relevant(text, to: "How long does the battery last?", maxTokens: 600)
        #expect(chosen.joined().contains("eighteen hours"))
        // The opening always comes along, so the model knows what the page is.
        #expect(chosen.first?.contains("Filler paragraph 1 ") == true)
        #expect(TokenEstimate.tokens(in: chosen.joined(separator: "\n")) <= 600 + chosen.count)
    }

    @Test func aShortPageGoesWhole() {
        let text = "Koru is a browser.\nIt runs on the Mac."
        #expect(PassageRanker.relevant(text, to: "Where does it run?") == ["Koru is a browser.\nIt runs on the Mac."])
    }

    @Test func noMatchingWordsFallsBackToTheStart() {
        let text = page(paragraphs: 200)
        let chosen = PassageRanker.relevant(text, to: "zzz qqq?", maxTokens: 300)
        #expect(!chosen.isEmpty)
        #expect(chosen[0].hasPrefix("Paragraph 1."))
    }

    @Test func wordsIgnoreAccentsCaseAndCommonWords() {
        #expect(PassageRanker.words("¿Qué dice la PÁGINA sobre Batería?") == ["sobre", "bateria"]) // english-check: ignore
    }

    @Test func promptsNameTheLanguage() {
        #expect(AssistantPrompts.translationInstructions(to: "es").contains("Spanish"))
        #expect(AssistantPrompts.summaryInstructions(answerLanguage: "fr").contains("French"))
        #expect(AssistantPrompts.askPrompt("Why?", title: "T", passages: ["a", "b"]).hasSuffix("Question: Why?"))
        #expect(AssistantPrompts.followUpPrompt("And then?", newPassages: []) == "And then?")
    }

    @Test func questionsAreRecognized() {
        #expect(AssistantQuestion.looksLikeQuestion("what does this cost?"))
        #expect(AssistantQuestion.looksLikeQuestion("¿qué dice del precio")) // english-check: ignore
        #expect(AssistantQuestion.looksLikeQuestion("how do I install it"))
        #expect(!AssistantQuestion.looksLikeQuestion("github.com"))
        #expect(!AssistantQuestion.looksLikeQuestion("cats?"))
        #expect(!AssistantQuestion.looksLikeQuestion("https://a.com/?q=1 x"))
        #expect(!AssistantQuestion.looksLikeQuestion("best pizza near me"))
    }

    @Test func aQuestionInCommandBarAsksThePage() throws {
        let entry = try #require(AssistantQuestion.suggestion(for: "what is the price? ", in: CommandCatalog(CommandCatalog.everyCommand)))
        #expect(entry.invocation == CommandInvocation(.aiAsk, ["question": .string("what is the price?")]))
        #expect(entry.choiceTitle == "what is the price?")
        #expect(AssistantQuestion.suggestion(for: "news", in: CommandCatalog(CommandCatalog.everyCommand)) == nil)
    }

    @Test func assistantCommandsAreValidAndReadOnlyForAgents() throws {
        let catalog = CommandCatalog(CommandCatalog.everyCommand)
        _ = try catalog.validate(CommandInvocation(.aiSummarize))
        _ = try catalog.validate(CommandInvocation(.aiTranslate, ["language": .string("es")]))
        _ = try catalog.validate(CommandInvocation(.aiAsk, ["question": .string("Why?")]))
        #expect(throws: CommandError.wrongType("question", expected: .string)) {
            try catalog.validate(CommandInvocation(.aiAsk, ["question": .integer(1)]))
        }
        #expect(MCPServer.readOnlyTools.isSuperset(of: [.aiSummarize, .aiTranslate, .aiAsk, .aiStatus]))
        #expect(catalog.descriptor(.aiCopy)?.availableToAgents == false)
    }

    @Test func markdownBecomesPlainText() {
        #expect(AssistantText.clean("## Key points\n- **Fast**: yes\n* Small") == "Key points\n• Fast: yes\n• Small")
        #expect(AssistantText.clean("  - nested") == "  • nested")
    }

    @Test func cleanedTextOnlyGrowsWhileStreaming() {
        let full = "Intro.\n- **Bold** point\n- Another"
        var previous = ""
        for end in full.indices.dropFirst() {
            let cleaned = AssistantText.clean(String(full[..<end]))
            #expect(cleaned.hasPrefix(previous), "\(cleaned.debugDescription) doesn't continue \(previous.debugDescription)")
            previous = cleaned
        }
    }
}
