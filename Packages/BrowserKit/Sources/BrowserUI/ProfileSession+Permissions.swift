import BrowserCore
import Foundation
import WebEngine
import WebKit

/// What sites may use, the questions pages ask, blocked pop-ups and notifications.
extension ProfileSession {
    /// The site's decision, counting a "Don't Allow" from a prompt that wasn't remembered.
    func decision(_ permission: SitePermission, for site: String) -> PermissionDecision {
        let saved = permissions.decision(permission, for: site)
        if saved == .ask, unsavedDenials.contains(Self.key(permission, site)) { return .deny }
        return saved
    }

    func setPermission(_ permission: SitePermission, _ decision: PermissionDecision, for site: String) {
        permissions.set(permission, decision, for: site)
        unsavedDenials.remove(Self.key(permission, site))
        quietRequests.settle(with: permissions)
        if decision == .deny {
            for (id, page) in pages where SitePermissionStore.site(of: tabs.tab(id)?.url ?? page.state.url) == site {
                page.stopCapture(permission)
            }
        }
        if permission == .notifications, decision == .allow, !isEphemeral { WebNotificationCenter.shared.requestAuthorization() }
    }

    func resetPermissions(for site: String) {
        permissions.reset(site)
        unsavedDenials = unsavedDenials.filter { !$0.hasSuffix(" " + site) }
    }

    func removeAllPermissions() {
        permissions.removeAll()
        unsavedDenials = []
    }

    /// Answers a page's request: from what's remembered, or by asking the person.
    func decide(_ request: PermissionRequest, in webView: WKWebView) async -> Bool {
        // Private: notifications would outlive the session in Notification Center.
        if isEphemeral, request.permissions.contains(.notifications) { return false }
        var effective = SitePermissionStore()
        for permission in request.permissions {
            effective.set(permission, decision(permission, for: request.site), for: request.site)
        }
        let outcome = request.outcome(in: effective)
        switch outcome {
        case .decided(let allowed):
            return allowed
        case .ask, .quiet:
            // Only the asking tab waits: its question shows while it's on screen (`PermissionPopover`).
            guard let tab = tabID(of: webView) else { return false }
            let pageSite = SitePermissionStore.site(of: webView.url)
            return await quietRequests.wait(for: request, tab: tab, pageSite: pageSite, prompting: outcome == .ask)
        }
    }

    /// Brings up the question for a request waiting behind the address icon; returns its answer.
    func review(_ entry: QuietPermissionQueue.Entry) async -> Bool {
        await quietRequests.wait(for: entry.request, tab: entry.tab, pageSite: entry.pageSite, prompting: true)
    }

    /// Answers the question a tab shows. Nil when it shows none.
    func answerPrompt(in tab: Tab.ID, _ answer: PermissionPrompt.Answer) -> PermissionRequest? {
        guard let entry = quietRequests.prompt(in: tab) else { return nil }
        let allowed = apply(answer, to: entry.request)
        quietRequests.answer(entry.id, allowed: allowed)
        return entry.request
    }

    private func apply(_ answer: PermissionPrompt.Answer, to request: PermissionRequest) -> Bool {
        for permission in request.permissions {
            if answer.remember {
                setPermission(permission, answer.allow ? .allow : .deny, for: request.site)
            } else if !answer.allow {
                unsavedDenials.insert(Self.key(permission, request.site))
            }
        }
        if answer.allow, request.permissions.contains(.notifications) { WebNotificationCenter.shared.requestAuthorization() }
        return answer.allow
    }

    private static func key(_ permission: SitePermission, _ site: String) -> String { "\(permission.rawValue) \(site)" }

    /// The tab showing a web view, if it belongs to this profile.
    func tabID(of webView: WKWebView) -> Tab.ID? {
        pages.first { $0.value.webView === webView }?.key
    }

    /// Takes a blocked pop-up out of the list, to open it: the newest when `url` is nil.
    func takeBlockedPopUp(_ url: URL?, in tab: Tab.ID) -> URL? {
        blockedPopUps.take(url, in: tab)
    }

    /// The live page of a tab, without waking a sleeping one.
    func awakePage(_ id: Tab.ID) -> PageController? { pages[id] }

    func connectNotifications() {
        notifications.installHandler(in: userContentController)
        notifications.permission = { [weak self] site in
            guard let self, !isEphemeral else { return .deny }
            return decision(.notifications, for: site)
        }
        notifications.request = { [weak self] request, webView in
            guard let self else { return false }
            return await decide(request, in: webView)
        }
        notifications.show = { [weak self] notification, webView in
            guard let self, !isEphemeral, let tab = tabID(of: webView) else { return }
            WebNotificationCenter.shared.post(notification, profile: profileID, tab: tab)
        }
        notifications.close = { site, id in WebNotificationCenter.shared.remove(id, site: site) }
    }
}
