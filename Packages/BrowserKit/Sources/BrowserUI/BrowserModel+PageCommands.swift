import BrowserCore
import WebEngine

/// Moving through a page's history, reloading, and reading or acting on a page.
extension BrowserModel {
    static let pageCommands = [
        CommandRunner([.pageReload, .pageBack, .pageForward, .pageStop, .pageHistory, .pageGoToHistory, .pageRead, .pageSnapshot,
                       .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress, .pageDialog]) { model, invocation, _ in
            try await model.runPageCommand(invocation)
        },
    ]

    private func runPageCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .pageReload: try requirePage().reload()
        case .pageBack: try requirePage().goBack()
        case .pageForward: try requirePage().goForward()
        case .pageStop: try requirePage().stopLoading()
        case .pageHistory:
            let page = try invocation.string("id").map { session.page(for: try tabID($0)) } ?? requirePage()
            return try runHistory(invocation, on: page)
        case .pageGoToHistory:
            if invocation.boolean("newTab") == true { return try openHistoryInNewTab(invocation.integer("offset") ?? 0) }
            return try runHistory(invocation, on: requirePage())
        // Page content
        case .pageRead, .pageSnapshot:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            return try await readPage(invocation, in: id)
        case .pageFind, .pageClick, .pageType, .pageScroll, .pageScreenshot, .pageWait, .pagePress:
            return try await runPageTool(invocation, in: try invocation.string("id").map(tabID) ?? requireSelected())
        case .pageDialog:
            return try runPageDialog(invocation, in: try invocation.string("id").map(tabID) ?? requireSelected(), of: session)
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
