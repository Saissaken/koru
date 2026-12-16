import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Agents' hands on a page: find, click, type, press keys, scroll, wait and look. They work in the tab's own
/// web view, in the background, so the user's selection and focus never move. They reach into
/// the page's frames and open shadow roots; see `PageController.perform(_:)`.
extension BrowserModel {
    func runPageTool(_ invocation: CommandInvocation, in id: Tab.ID, of session: ProfileSession? = nil) async throws -> CommandResult {
        let page = (session ?? self.session).page(for: id)
        page.ensureViewport(selectedPage?.webView.bounds.size ?? .zero)
        // Waiting has its own clock, and words can show while the page still loads.
        if let wait = try PageWait(invocation) {
            let details = try await page.wait(for: wait)
            return try .json(JSONValue.object(describe(page, id, details)))
        }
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
        var details = try await page.perform(action)

        if action.mayNavigate {
            // Give a click or a submit a moment to start loading, then let it finish.
            try await Task.sleep(for: .milliseconds(300))
            try await waitWhileLoading(page)
        }
        details = describe(page, id, details)
        if action.mayNavigate { details["navigated"] = .bool(page.state.url != before) }
        return try .json(JSONValue.object(details))
    }

    /// An action's details with the tab it happened in and where that tab is now.
    private func describe(_ page: PageController, _ id: Tab.ID, _ details: [String: JSONValue]) -> [String: JSONValue] {
        var details = details
        let state = page.state
        details["tab"] = .string(id.uuidString)
        details["title"] = .string(state.title)
        details["url"] = state.url.map { JSONValue.string($0.absoluteString) } ?? JSONValue.null
        details["isLoading"] = .bool(state.isLoading)
        return details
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
        agent.adopt(newTab, openedFrom: opener)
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
