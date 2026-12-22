import Foundation
import Testing
@testable import BrowserCore

@Suite struct AgentDialogTests {
    func invocation(_ arguments: [String: CommandValue] = [:]) throws -> CommandInvocation {
        let invocation = CommandInvocation(.pageDialog, arguments)
        _ = try CommandCatalog().validate(invocation)
        return invocation
    }

    @Test func hiddenPagesWaitOnlyForAWorkingAgent() {
        var page = PageInterruptions()
        #expect(page.dialog(isOnScreen: false) == .waitUntilShown)
        #expect(page.dialog(isOnScreen: false, agentIsWorking: true) == .holdForAgent)
        // On screen, the person answers, as before.
        #expect(page.dialog(isOnScreen: true, agentIsWorking: true) == .show(offersToBlock: true))
    }

    @Test func aDialogLoopRunsOutForAgents() {
        var page = PageInterruptions()
        for _ in 0..<AgentDialog.maxPerSite { #expect(page.dialog(isOnScreen: false, agentIsWorking: true) == .holdForAgent) }
        #expect(page.dialog(isOnScreen: false, agentIsWorking: true) == .refuse)
        page.pageDidCommit(host: "other.example", startedByKoru: false)
        #expect(page.dialog(isOnScreen: false, agentIsWorking: true) == .holdForAgent)
    }

    @Test func blockedDialogsStayBlockedForAgents() {
        var page = PageInterruptions()
        page.blockDialogs()
        #expect(page.dialog(isOnScreen: false, agentIsWorking: true) == .refuse)
    }

    @Test func describesWhatWaits() throws {
        let dialog = AgentDialog(kind: .prompt, message: String(repeating: "x", count: 5_000), site: "shop.example", defaultText: "1")
        #expect(dialog.message.count == 2_000)
        let json = dialog.json
        #expect(json["kind"]?.stringValue == "prompt")
        #expect(json["site"]?.stringValue == "shop.example")
        #expect(json["defaultText"]?.stringValue == "1")
        #expect(json["untrusted"] == .bool(true))
        #expect(dialog.blockingReason.contains("page.dialog"))
        // Only prompts have a prefilled answer; an embedded page without a host has no site.
        let alert = AgentDialog(kind: .alert, message: "Hi", site: "", defaultText: "ignored")
        #expect(alert.defaultText == nil)
        #expect(alert.json["site"] == .null)
    }

    @Test func readsTheAnswer() throws {
        #expect(try AgentDialogAnswer(invocation()) == nil)
        #expect(try AgentDialogAnswer(invocation(["answer": .string("accept")])) == .accept(text: nil))
        #expect(try AgentDialogAnswer(invocation(["answer": .string(" Dismiss ")])) == .dismiss)
        #expect(try AgentDialogAnswer(invocation(["answer": .string("accept"), "text": .string("42")])) == .accept(text: "42"))
        #expect(throws: CommandError.self) { try AgentDialogAnswer(invocation(["answer": .string("maybe")])) }
        #expect(throws: CommandError.missingArgument("answer")) { try AgentDialogAnswer(invocation(["text": .string("42")])) }
    }

    @Test func whatThePageGets() {
        let prompt = AgentDialog(kind: .prompt, message: "How many?", site: nil, defaultText: "1")
        #expect(AgentDialogAnswer.accept(text: "3").promptResult(for: prompt) == "3")
        #expect(AgentDialogAnswer.accept(text: nil).promptResult(for: prompt) == "1")
        #expect(AgentDialogAnswer.dismiss.promptResult(for: prompt) == nil)
        #expect(AgentDialogAnswer.accept(text: nil).confirmed)
        #expect(!AgentDialogAnswer.dismiss.confirmed)
    }

    @Test func mcpTellsAgentsToAnswerDialogs() {
        #expect(MCPServer.instructions.contains("page_dialog"))
    }
}
