import AppKit
import BrowserCore
import Foundation

/// `agents.askAboutPage`: a new chat in the Claude app about the current tab, for the person to send.
/// Koru is an MCP server, so it can't start a chat by itself; Claude's documented
/// `claude://claude.ai/new?q=` link fills in the message box instead.
extension BrowserModel {
    static let askClaudeCommands = [
        CommandRunner([.agentsAskAboutPage]) { model, invocation, _ in try model.askClaudeAboutPage(invocation) },
    ]

    func askClaudeAboutPage(_ invocation: CommandInvocation) throws -> CommandResult {
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        guard let tab = tabs.tab(id), let url = tab.url else { throw CommandError.unavailable("This tab has no page to ask about.") }
        let prompt = AskClaudePrompt(title: tab.displayTitle, url: url, sharedTabID: shareWithConnectedClaude(id),
                                     question: invocation.string("question") ?? "")
        guard let link = prompt.claudeURL else { throw CommandError.unavailable("This page can't be sent to Claude.") }
        guard NSWorkspace.shared.urlForApplication(toOpen: link) != nil else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(prompt.text, forType: .string)
            return CommandResult(String(localized: "The Claude app isn't installed. The page is copied: paste it in Claude."))
        }
        NSWorkspace.shared.open(link)
        return CommandResult(String(localized: "Opened in Claude. Send it there."))
    }

    /// Shares the tab with agents when the Claude app is connected to Koru and may use it, so Claude
    /// can read the page itself. Never a private window, never a tab outside the agents' profile.
    private func shareWithConnectedClaude(_ id: Tab.ID) -> Tab.ID? {
        let claude = AgentClientKind.claudeDesktop.displayName
        guard agents.access.clients.contains(where: { $0.name == claude }), !isPrivate, agentSession === session else { return nil }
        agents.activity.share(id)
        return id
    }
}
