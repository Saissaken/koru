import BrowserCore
import WebEngine

/// Moving through a page's history, reloading, and reading or acting on a page.
extension BrowserModel {
    static let pageCommands = [
        CommandRunner([.pageReload, .pageBack, .pageForward, .pageStop, .pageHistory, .pageGoToHistory, .pageRead, .pageSnapshot,
                       .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress, .pageDialog]) { model, invocation, source in
            try await model.runPageCommand(invocation, model.commandContext(for: source))
        },
    ]

    /// One implementation for the user and agents: the context gives the session and the tab
    /// (the selected one, or the agent's own) (AR-02).
    private func runPageCommand(_ invocation: CommandInvocation, _ context: CommandContext) async throws -> CommandResult {
        let session = commandSession(context)
        switch invocation.id {
        case .pageReload: session.page(for: try commandTab(invocation, context)).reload()
        case .pageBack: session.page(for: try commandTab(invocation, context)).goBack()
        case .pageForward: session.page(for: try commandTab(invocation, context)).goForward()
        case .pageStop: session.page(for: try commandTab(invocation, context)).stopLoading()
        case .pageHistory:
            return try runHistory(invocation, on: session.page(for: try commandTab(invocation, context)))
        case .pageGoToHistory:
            if invocation.boolean("newTab") == true {
                // An agent opens pages with tabs.open; newTab is ⌘-click on the user's own Back and Forward.
                guard !context.isAgent else { throw CommandError.unavailable("Agents open new tabs with tabs.open.") }
                return try openHistoryInNewTab(invocation.integer("offset") ?? 0)
            }
            return try runHistory(invocation, on: session.page(for: try commandTab(invocation, context)))
        // Page content
        case .pageRead, .pageSnapshot:
            return try await readPage(invocation, in: try commandTab(invocation, context), of: session)
        case .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress:
            return try await runPageTool(invocation, in: try commandTab(invocation, context), of: session, byAgent: context.isAgent)
        case .pageDialog:
            return try runPageDialog(invocation, in: try commandTab(invocation, context), of: session)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    func requirePage() throws -> PageController {
        guard let page = selectedPage else { throw CommandError.unavailable("No page is open.") }
        return page
    }
}
