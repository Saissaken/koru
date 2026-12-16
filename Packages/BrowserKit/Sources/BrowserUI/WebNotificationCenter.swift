import AppKit
import BrowserCore
import Foundation
@preconcurrency import UserNotifications
import WebEngine

/// Shows websites' notifications as macOS notifications, grouped by site, and brings their tab
/// forward when clicked.
@MainActor
final class WebNotificationCenter: NSObject {
    static let shared = WebNotificationCenter()

    /// A notification was clicked: show this tab and tell its page.
    var onClick: ((_ profile: Profile.ID, _ tab: Tab.ID, _ id: String) -> Void)?
    /// A watched page's notification was clicked: open the page.
    var onOpenWatched: ((_ profile: Profile.ID, _ url: URL) -> Void)?
    /// Off in the smoke test, which can't answer macOS's own question. Posted ones are kept in `posted`.
    var deliversToSystem = true
    private(set) var posted: [WebNotification] = []

    /// Site and page notification id → the identifier macOS knows it by (`PageBridge.notificationIdentifier`).
    private var identifiers: [String: String] = [:]
    /// Keys of `identifiers`, oldest first, so a page posting endlessly can't grow it without end.
    private var identifierOrder: [String] = []
    private static let maxIdentifiers = 500
    private var isDelegateSet = false

    private var center: UNUserNotificationCenter {
        let center = UNUserNotificationCenter.current()
        if !isDelegateSet {
            center.delegate = self
            isDelegateSet = true
        }
        return center
    }

    /// Asks macOS once to let Koru show notifications. Called when a person allows a site.
    func requestAuthorization() {
        guard deliversToSystem else { return }
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func post(_ notification: WebNotification, profile: Profile.ID, tab: Tab.ID) {
        posted.append(notification)
        if posted.count > 50 { posted.removeFirst() }
        guard deliversToSystem else { return }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = notification.site
        content.body = notification.body
        content.threadIdentifier = notification.site
        if !notification.isSilent { content.sound = .default }
        content.userInfo = ["profile": profile.uuidString, "tab": tab.uuidString, "id": notification.id]
        let identifier = PageBridge.notificationIdentifier(site: notification.site, tag: notification.tag, id: notification.id)
        let key = Self.key(site: notification.site, id: notification.id)
        if identifiers.updateValue(identifier, forKey: key) == nil { identifierOrder.append(key) }
        if identifierOrder.count > Self.maxIdentifiers {
            let oldest = identifierOrder.removeFirst()
            identifiers[oldest] = nil
        }
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { _ in }
    }

    /// Tells you a watched page met its condition. Clicking it opens the page.
    func postWatch(_ watch: PageWatch, body: String) {
        guard deliversToSystem else { return }
        let content = UNMutableNotificationContent()
        // The title is the page's own: no direction or invisible characters in Notification Center.
        let title = PageBridge.displayText(watch.title, limit: 200)
        content.title = title.isEmpty ? (watch.url.host ?? watch.url.absoluteString) : title
        content.subtitle = watch.condition ?? String(localized: "Watched Page")
        content.body = body
        content.threadIdentifier = "watch \(watch.id.uuidString)"
        content.sound = .default
        content.userInfo = ["profile": watch.profileID.uuidString, "watchURL": watch.url.absoluteString]
        let identifier = "watch \(watch.id.uuidString) \(Date().timeIntervalSince1970)"
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { _ in }
    }

    /// Withdraws a notification the site showed. Another site's id finds nothing.
    func remove(_ id: String, site: String) {
        let key = Self.key(site: site, id: id)
        guard let identifier = identifiers.removeValue(forKey: key) else { return }
        identifierOrder.removeAll { $0 == key }
        guard deliversToSystem else { return }
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    private static func key(site: String, id: String) -> String { "\(site) \(id)" }

    /// Whether macOS lets Koru show notifications, for Settings.
    func systemAllows() async -> Bool? {
        guard deliversToSystem else { return nil }
        let center = center
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<UNAuthorizationStatus, Never>) in
            center.getNotificationSettings { settings in continuation.resume(returning: settings.authorizationStatus) }
        }
        switch status {
        case .authorized, .provisional: return true
        case .denied: return false
        default: return nil
        }
    }
}

extension WebNotificationCenter: UNUserNotificationCenterDelegate {
    /// Shows sites' notifications even while Koru is in front, as Safari does.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let profile = (info["profile"] as? String).flatMap(UUID.init(uuidString:)),
           let url = (info["watchURL"] as? String).flatMap(URL.init(string:)) {
            await MainActor.run { WebNotificationCenter.shared.onOpenWatched?(profile, url) }
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let profile = (info["profile"] as? String).flatMap(UUID.init(uuidString:)),
              let tab = (info["tab"] as? String).flatMap(UUID.init(uuidString:)),
              let id = info["id"] as? String else { return }
        await MainActor.run {
            WebNotificationCenter.shared.onClick?(profile, tab, id)
        }
    }
}
