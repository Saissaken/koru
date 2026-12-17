import AppKit
import BrowserCore
import Observation

/// Handoff: offers the tab in front to the user's iPhone and iPad, which show it to open there.
/// Follows the selected tab, its address and title, private browsing and the setting.
/// Never offers a private page. See `Handoff` for which pages may leave this Mac.
@MainActor
final class HandoffPublisher {
    private weak var model: BrowserModel?
    private var activity: NSUserActivity?
    /// The page on offer now, nil when none is.
    private(set) var offered: Handoff.Page?

    init(model: BrowserModel) {
        self.model = model
        follow()
    }

    private func follow() {
        guard let model else { return stop() }
        let page = withObservationTracking {
            Handoff.page(url: model.tabs.selected?.url, title: model.tabs.selected?.title ?? "",
                         isPrivate: model.isPrivate || model.isLocked, isEnabled: model.settings.handsOffPages)
        } onChange: {
            Task { @MainActor [weak self] in self?.follow() }
        }
        offer(page)
    }

    private func offer(_ page: Handoff.Page?) {
        guard page != offered else { return }
        offered = page
        guard let page else { return stop() }
        let activity = activity ?? NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        activity.webpageURL = page.url
        activity.title = page.title
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = false
        activity.isEligibleForPublicIndexing = false
        self.activity = activity
        activity.becomeCurrent()
    }

    private func stop() {
        offered = nil
        activity?.invalidate()
        activity = nil
    }
}
