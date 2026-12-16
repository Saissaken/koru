import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Agents' hands on a page: find, click, type, scroll and look. They work in the tab's own
/// web view, in the background, so the user's selection and focus never move.
extension BrowserModel {
    func runPageTool(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil) async throws -> CommandResult {
        let page = (session ?? self.session).page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        try await waitWhileLoading(page)

        if invocation.id == .pageScreenshot {
            let shot = try await page.screenshotJPEG()
            let state = page.state
            var result = try CommandResult.json(PageShot(id: id, title: state.title, url: state.url, width: shot.width, height: shot.height))
            result.images = [CommandImage(data: shot.data, mimeType: "image/jpeg")]
            return result
        }

        guard let action = try PageAction(invocation) else {
            throw CommandError.unavailable("\(invocation.id) isn't a page tool.")
        }
        let before = page.state.url
        let raw = try await page.runAgentScript(PageAction.script, input: action.input)
        guard case .object(var details) = try PageAction.result(from: raw) else { return CommandResult(raw) }

        if action.mayNavigate {
            // Give a click or a submit a moment to start loading, then let it finish.
            try await Task.sleep(for: .milliseconds(300))
            try await waitWhileLoading(page)
        }
        let state = page.state
        details["tab"] = .string(id.uuidString)
        details["title"] = .string(state.title)
        details["url"] = state.url.map { JSONValue.string($0.absoluteString) } ?? JSONValue.null
        details["isLoading"] = .bool(state.isLoading)
        if action.mayNavigate { details["navigated"] = .bool(state.url != before) }
        return try .json(JSONValue.object(details))
    }

    /// Waits up to ten seconds for a page that is still loading.
    private func waitWhileLoading(_ page: PageController) async throws {
        for _ in 0..<50 where page.state.isLoading || page.state.url == nil {
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Pages that an agent's tab opens (target=_blank, window.open) belong to the agent and stay
    /// in the background, unless the user is following or is looking at that tab.
    func pageOpened(_ newTab: Tab.ID, from opener: Tab.ID, in session: ProfileSession) -> Bool {
        guard agent.tabs.contains(opener), session.tabs.selectedID != opener else { return true }
        agent.adopt(newTab)
        return agent.isFollowing
    }
}

struct PageShot: Encodable {
    var id: UUID
    var title: String
    var url: URL?
    var width: Int
    var height: Int
}
