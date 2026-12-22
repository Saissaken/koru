import BrowserCore
import WebEngine

/// What split view adds to the pages on screen: Open Link Beside in a link's right-click menu,
/// and synced scrolling (`split.syncScroll`), where scrolling one page scrolls the others to the
/// same fraction of their height.
@MainActor
final class SplitPages {
    private weak var model: BrowserModel?
    private var linked: [PageController] = []
    private var synced: [PageController] = []

    init(model: BrowserModel) {
        self.model = model
    }

    /// The pages on screen with their tabs, left to right, and whether their split syncs scrolling.
    func show(_ pages: [PageController?], tabs ids: [Tab.ID?], syncsScroll: Bool) {
        var shown: [(page: PageController, id: Tab.ID)] = []
        for (page, id) in zip(pages, ids) {
            if let page, let id { shown.append((page, id)) }
        }
        for page in linked where !shown.contains(where: { $0.page === page }) { page.onOpenLinkBeside = nil }
        for (page, id) in shown {
            page.onOpenLinkBeside = { [weak self] url in self?.model?.openLinkBeside(url, from: id) }
        }
        linked = shown.map(\.page)
        syncScrolling(syncsScroll && shown.count > 1 ? linked : [])
    }

    private func syncScrolling(_ pages: [PageController]) {
        for page in synced where !pages.contains(where: { $0 === page }) {
            page.syncsScroll = false
            page.onScrollFraction = nil
        }
        for page in pages {
            page.syncsScroll = true
            page.onScrollFraction = { [weak self, weak page] fraction in
                guard let self, let page else { return }
                for other in synced where other !== page { other.scroll(toFraction: fraction) }
            }
        }
        synced = pages
    }
}
