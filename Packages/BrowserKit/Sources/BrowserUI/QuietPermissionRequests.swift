import BrowserCore
import Foundation
import Observation

/// Site requests waiting for an answer: behind a small icon by the address, or as the question
/// their tab shows; the page waits for its answer (see `QuietPermissionQueue`). One per profile.
@MainActor
@Observable
final class QuietPermissionRequests {
    private(set) var queue = QuietPermissionQueue()
    @ObservationIgnored private var waiters: [UUID: [CheckedContinuation<Bool, Never>]] = [:]

    /// Waits until the request is answered. No at once when the tab already has too many waiting.
    func wait(for request: PermissionRequest, tab: Tab.ID, pageSite: String?, prompting: Bool = false) async -> Bool {
        guard let id = queue.add(request, tab: tab, pageSite: pageSite, prompting: prompting) else { return false }
        return await withCheckedContinuation { waiters[id, default: []].append($0) }
    }

    /// The request a tab's icon shows.
    func waiting(in tab: Tab.ID) -> QuietPermissionQueue.Entry? { queue.waiting(in: tab) }

    /// The question a tab shows.
    func prompt(in tab: Tab.ID) -> QuietPermissionQueue.Entry? { queue.prompt(in: tab) }

    func answer(_ id: UUID, allowed: Bool) {
        _ = queue.remove(id)
        resume(id, allowed)
    }

    /// The tab went to another site, or closed (`site` nil): its requests are refused.
    func leave(_ tab: Tab.ID, to site: String?) {
        guard queue.entries.contains(where: { $0.tab == tab }) else { return }
        for entry in queue.leave(tab, to: site) { resume(entry.id, false) }
    }

    /// A choice made in Settings or with `permissions.set` answers what it covers.
    func settle(with store: SitePermissionStore) {
        guard !queue.entries.isEmpty else { return }
        for (entry, allowed) in queue.settled(by: store) { resume(entry.id, allowed) }
    }

    private func resume(_ id: UUID, _ allowed: Bool) {
        for waiter in waiters.removeValue(forKey: id) ?? [] { waiter.resume(returning: allowed) }
    }
}
