#if DEBUG
import BrowserCore
import Foundation

extension SmokeTest {
    /// A `confirm` or `prompt` in an agent's background tab waits for the agent's answer instead
    /// of getting a silent Cancel, and never shows over the user's tab.
    static func checkAgentDialogs(model: BrowserModel) async throws {
        let agent = CommandSource.agent("Smoke")
        // The user has a tab of their own on screen, even when this area runs alone on a fresh
        // window: a window with no tab would show the agent's new tab, and its dialog with it.
        let opened = model.tabs.selectedID == nil ? URL(string: "https://example.com/").flatMap {
            model.openTab($0, in: model.profiles.activeID, selected: true)?.id
        } : nil
        let userTab = model.tabs.selectedID
        func run(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) async throws -> String {
            try await model.run(CommandInvocation(id, arguments), from: agent).text
        }
        _ = try await run(.tabsOpen, ["text": .string("example.com"), "newTab": .boolean(true)])
        guard let tab = model.agents.activity.focus else { return try expect(false, "the agent has a tab for dialogs") }
        let page = model.page(for: tab)
        try await waitUntil("the agent's page loads") { page.state.isLoading == false && page.state.url != nil }
        page.webView.loadHTMLString("""
            <!doctype html><title>Dialogs</title>
            <button onclick="document.title = confirm('Delete everything?') ? 'deleted' : 'kept'">Delete</button>
            <button onclick="document.title = 'name ' + prompt('Your name?', 'Ann')">Name</button>
            """, baseURL: URL(string: "https://example.com/"))
        try await waitUntil("the dialog page loads") { page.state.title == "Dialogs" && !page.state.isLoading }
        // A failure says what the page shows instead, and where.
        func waitForDialog(_ what: String, _ condition: () -> Bool) async throws {
            do {
                try await waitUntil(what, condition)
            } catch {
                let window = page.webView.window.map { String(describing: type(of: $0)) } ?? "none"
                say("  · the page's title: \(page.state.title), dot on its tab: \(page.state.hasWaitingDialog), "
                    + "its window: \(window), selected: \(model.tabs.selectedID == tab), runs hidden: \(page.runsWhileHidden)")
                throw error
            }
        }

        let clicked = try await run(.pageClick, ["text": .string("Delete")])
        try await waitForDialog("the confirm waits for the agent") { page.agentDialog != nil }
        say("  · page.click that opens a confirm answers: \(clicked.prefix(300))")
        let waiting = try await run(.pageDialog)
        try expect(waiting.contains("Delete everything?") && waiting.contains("confirm"), "page.dialog says what waits (\(waiting.prefix(300)))")
        do {
            _ = try await run(.pageRead)
            try expect(false, "page.read says the page waits for a dialog")
        } catch let error as CommandError {
            try expect(error.description.contains("page.dialog"), "page.read points to page.dialog (\(error))")
        }
        _ = try await run(.pageDialog, ["answer": .string("accept")])
        try await waitUntil("accepting the confirm runs the page on") { page.state.title == "deleted" }

        _ = try await run(.pageClick, ["text": .string("Name")])
        try await waitForDialog("the prompt waits for the agent") { page.agentDialog?.kind == .prompt }
        _ = try await run(.pageDialog, ["answer": .string("accept"), "text": .string("Koru")])
        try await waitUntil("the prompt gets the agent's text") { page.state.title == "name Koru" }

        // Going elsewhere answers Cancel instead of leaving the page stuck.
        _ = try await run(.pageClick, ["text": .string("Delete")])
        try await waitForDialog("a third dialog waits") { page.agentDialog != nil }
        page.reload()
        try expect(page.agentDialog == nil, "reloading answers the waiting dialog")

        try expect(model.tabs.selectedID == userTab, "an agent's dialog never takes the user's tab")
        _ = try await run(.tabsClose, ["id": .string(tab.uuidString)])
        if let opened { model.close(opened) }
    }
}
#endif
