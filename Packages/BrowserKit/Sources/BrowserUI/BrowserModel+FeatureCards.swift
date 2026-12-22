import AppKit
import BrowserCore
import FeatureKit
import Foundation
import WebEngine

/// What features may show and read: a card over the page, a confirmation, a tab's text.
extension BrowserModel {
    public func pageContent(for source: CommandSource, tabID raw: String?) async throws -> PageContent {
        // ai.summarize, ai.translate and ai.ask take an id: agents read only their own and shared tabs.
        let context = commandContext(for: source)
        let session = commandSession(context)
        let id = try context.tab(raw) { session.tabs.tab($0) != nil }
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
