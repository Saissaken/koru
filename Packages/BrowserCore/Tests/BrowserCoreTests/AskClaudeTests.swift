import Foundation
import Testing
@testable import BrowserCore

@Suite struct AskClaudeTests {
    let page = URL(string: "https://example.com/a?b=1&c=2")!

    @Test func thePageComesFirstAndTheQuestionLast() {
        let prompt = AskClaudePrompt(title: "Example", url: page, question: "  What is this?  ")
        #expect(prompt.text == "About this page: Example\nhttps://example.com/a?b=1&c=2\n\nWhat is this?")
    }

    @Test func withoutAQuestionTheCursorWaitsAfterThePage() {
        let prompt = AskClaudePrompt(title: "", url: page)
        #expect(prompt.text == "About this page: https://example.com/a?b=1&c=2\nhttps://example.com/a?b=1&c=2\n\n")
    }

    @Test func aSharedTabTellsClaudeHowToReadIt() throws {
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let prompt = AskClaudePrompt(title: "Example", url: page, sharedTabID: id)
        #expect(prompt.text.contains("page_read tool, id 00000000-0000-0000-0000-000000000001."))
    }

    @Test func theLinkIsClaudesNewChatLinkWithEverythingEncoded() throws {
        let prompt = AskClaudePrompt(title: "A+B & C", url: page, question: "Why?")
        let link = try #require(prompt.claudeURL)
        #expect(link.absoluteString.hasPrefix("claude://claude.ai/new?q=About%20this%20page%3A%20A%2BB%20%26%20C%0A"))
        let query = try #require(URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value)
        #expect(query == prompt.text)
    }

    @Test func aLongQuestionIsCutToFitClaudesLimit() {
        let prompt = AskClaudePrompt(title: "Example", url: page, question: String(repeating: "x", count: 50_000))
        #expect(prompt.text.count == AskClaudePrompt.maxLength)
        #expect(prompt.text.hasPrefix("About this page: Example"))
    }

    @Test func isOnlyForPeople() throws {
        let descriptor = try #require(CommandCatalog().descriptor(.agentsAskAboutPage))
        #expect(!descriptor.availableToAgents)
    }
}
