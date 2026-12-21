import AppKit
import BrowserCore
import FeatureKit
import Foundation
import WebEngine

/// What features may show and read: a card over the page, a confirmation, a tab's text.
extension BrowserModel {
    public func pageContent(for source: CommandSource, tabID raw: String?) async throws -> PageContent {
        let session = source.isAgent ? agentSession : self.session
        let id: Tab.ID
        if let raw {
            id = try tabID(raw, in: session)
            // ai.summarize, ai.translate and ai.ask take an id: agents read only their own and shared tabs.
            if source.isAgent, !agent.mayUse(id) {
                throw CommandError.unavailable("That tab is the user's. Ask them to share it with Share Tab with Agents in \(commandBarKeys).")
            }
        } else {
            id = try source.agentID.map(requireAgentFocus) ?? requireSelected()
        }
        let page = session.page(for: id)
        // A page that is still loading has little text yet.
        for _ in 0..<50 where page.state.isLoading || page.state.url == nil { try await Task.sleep(for: .milliseconds(200)) }
        let content = await page.readableContent()
        let state = page.state
        return PageContent(
            tabID: id, title: state.title, url: state.url, text: content.text, selection: content.selection,
            language: content.language.isEmpty ? nil : content.language
        )
    }

    public func present(_ card: FeatureCard) {
        if card.tabID == nil { card.tabID = tabs.selectedID }
        if let shown = featureCard, shown !== card { shown.onClose?() }
        featureCard = card
        let announcement = card.title
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    public func dismiss(_ card: FeatureCard) {
        if featureCard === card { featureCard = nil }
    }

    public func showConfirmation(_ text: String, symbol: String) { showToast(text, symbol: symbol) }
}
