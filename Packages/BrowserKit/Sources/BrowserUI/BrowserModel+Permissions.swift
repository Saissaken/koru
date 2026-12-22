import AppKit
import BrowserCore
import Foundation
import WebEngine

/// Site permissions: what each website of the active profile may use.
extension BrowserModel {
    /// The active profile's choices, for Settings and the site's info.
    public var sitePermissions: SitePermissionStore { session.permissions }

    /// The site of the page on screen, if it's a website.
    public var currentPermissionSite: String? { SitePermissionStore.site(of: tabs.selected?.url) }

    func runPermissionCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .permissionsSet:
            let key = invocation.string("permission") ?? ""
            guard let permission = SitePermissionStore.permission(named: key) else { throw CommandError.invalidValue("permission", key) }
            let site = try permissionSite(invocation.string("site"))
            let decision: PermissionDecision
            if let text = invocation.string("decision") {
                guard let chosen = Self.decision(from: text) else { throw CommandError.invalidValue("decision", text) }
                decision = chosen
            } else {
                decision = session.permissions.toggled(permission, for: site)
            }
            setPermission(permission, decision, for: site)
            return try .json(SitePermissionInfo(site: site, permissions: info(for: site)))
        case .permissionsReset:
            let site = try permissionSite(invocation.string("site"))
            let hadBlockedJavaScript = !session.permissions.allowsJavaScript(on: site)
            session.resetPermissions(for: site)
            if hadBlockedJavaScript { reloadIfShowing(site) }
            return CommandResult("\(site) will ask again.")
        case .siteJavaScript:
            let site = try permissionSite(invocation.string("site"))
            let enabled = invocation.boolean("enabled") ?? !session.permissions.allowsJavaScript(on: site)
            setPermission(.javascript, enabled ? .allow : .deny, for: site)
            return CommandResult(enabled ? "JavaScript is on for \(site)." : "JavaScript is off for \(site).")
        case .siteCleanLinks:
            let site = try permissionSite(invocation.string("site"))
            let enabled = invocation.boolean("enabled") ?? !session.permissions.cleansLinks(on: site)
            setPermission(.cleanLinks, enabled ? .allow : .deny, for: site)
            return CommandResult(enabled
                ? "Links to \(site) lose their tracking parameters."
                : "Links to \(site) keep their tracking parameters.")
        case .permissionsOpenBlockedPopUp:
            return try openBlockedPopUp(invocation)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
    }

    /// Remembers a choice. A JavaScript choice reloads the page on screen when it's that site's,
    /// since it counts from the next load and a half-run page is worse than either.
    private func setPermission(_ permission: SitePermission, _ decision: PermissionDecision, for site: String) {
        let allowedJavaScript = session.permissions.allowsJavaScript(on: site)
        session.setPermission(permission, decision, for: site)
        if permission == .javascript, session.permissions.allowsJavaScript(on: site) != allowedJavaScript {
            reloadIfShowing(site)
        }
    }

    private func reloadIfShowing(_ site: String) {
        guard currentPermissionSite == site else { return }
        selectedPage?.reload()
    }

    /// The request waiting quietly in the tab on screen, for the icon by the address.
    public var waitingPermissionRequest: PermissionRequest? {
        tabs.selectedID.flatMap { session.quietRequests.waiting(in: $0)?.request }
    }

    /// The question on screen, in a popover by the address (`PermissionPopover`): the selected
    /// tab's first, then another pane's of the split.
    var permissionPrompt: QuietPermissionQueue.Entry? {
        let shown = (tabs.selectedID.map { [$0] } ?? []) + tabs.visibleIDs
        for tab in shown { if let entry = session.quietRequests.prompt(in: tab) { return entry } }
        return nil
    }

    /// `permissions.reviewRequest`: the question for the request behind the address icon.
    func reviewPermissionRequest() async throws -> CommandResult {
        guard let tab = tabs.selectedID, let entry = session.quietRequests.waiting(in: tab) else {
            throw CommandError.unavailable("No site is waiting for an answer in this tab.")
        }
        let allowed = await session.review(entry)
        return CommandResult(allowed ? "\(entry.request.site) is allowed." : "\(entry.request.site) isn't allowed.")
    }

    /// `permissions.answerRequest`: Allow or Don't Allow in the question on screen.
    func answerPermissionRequest(_ invocation: CommandInvocation) throws -> CommandResult {
        guard let allow = invocation.boolean("allow") else { throw CommandError.missingArgument("allow") }
        let answer = PermissionPrompt.Answer(allow: allow, remember: invocation.boolean("remember") ?? true)
        guard let tab = permissionPrompt?.tab, let request = session.answerPrompt(in: tab, answer) else {
            throw CommandError.unavailable("No site is asking in this tab.")
        }
        return CommandResult(allow ? "\(request.site) is allowed." : "\(request.site) isn't allowed.")
    }

    /// ⌘T entries for `permissions.set` on the current site: "Allow Camera on example.com"…
    var permissionChoices: [CommandChoice] {
        guard let site = currentPermissionSite else { return [] }
        return SitePermission.allCases.map { permission in
            let allow = session.permissions.toggled(permission, for: site) == .allow
            let name = permission.displayName
            let title = allow
                ? String(localized: "Allow \(name) on \(site)")
                : String(localized: "Block \(name) on \(site)")
            return CommandChoice(.string(permission.rawValue), title: title, keywords: [permission.rawValue, site])
        }
    }

    /// Shows the tab a notification came from and tells its page it was clicked.
    func openNotification(profile: Profile.ID, tab: Tab.ID, id: String) {
        guard profiles.profile(profile) != nil else { return }
        if profiles.activeID != profile { switchProfile(to: profile) }
        guard session.tabs.tab(tab) != nil else { return }
        select(tab)
        NSApp.activate()
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        guard let page = session.awakePage(tab) else { return }
        Task { await NotificationBridge.deliver("click", for: id, in: page) }
    }

    private func info(for site: String) -> [String: PermissionDecision] {
        Dictionary(uniqueKeysWithValues: session.permissions.rules(for: site).map { ($0.permission.rawValue, $0.decision) })
    }

    private func permissionSite(_ text: String?) throws -> String {
        if let text, !text.isEmpty {
            guard let site = SitePermissionStore.normalize(text) else { throw CommandError.invalidValue("site", text) }
            return site
        }
        guard let site = currentPermissionSite else { throw CommandError.unavailable("Open a website first, or name a site.") }
        return site
    }

    static func decision(from text: String) -> PermissionDecision? {
        switch text.lowercased() {
        case "allow", "allowed", "grant", "on", "true": .allow
        case "deny", "denied", "block", "blocked", "off", "false": .deny
        case "ask", "default", "reset", "prompt": .ask
        default: nil
        }
    }
}

extension SitePermission {
    var displayName: String {
        switch self {
        case .camera: String(localized: "Camera")
        case .microphone: String(localized: "Microphone")
        case .location: String(localized: "Location")
        case .notifications: String(localized: "Notifications")
        case .screenSharing: String(localized: "Screen Sharing")
        case .popups: String(localized: "Pop-ups")
        case .autoplay: String(localized: "Autoplay")
        case .javascript: String(localized: "JavaScript")
        case .cleanLinks: String(localized: "Clean Links")
        }
    }
}

extension BrowserModel {
    static let permissionCommands = [
        // An agent reads its own profile's choices, never a private session the user has open (AR-02).
        CommandRunner([.permissionsList]) { model, _, source in
            try .json(model.commandSession(model.commandContext(for: source)).permissions.infos)
        },
        CommandRunner([.permissionsSet, .permissionsReset, .siteJavaScript, .siteCleanLinks, .permissionsOpenBlockedPopUp]) { model, invocation, _ in
            try model.runPermissionCommand(invocation)
        },
        CommandRunner([.permissionsReviewRequest]) { model, _, _ in try await model.reviewPermissionRequest() },
        CommandRunner([.permissionsAnswerRequest]) { model, invocation, _ in try model.answerPermissionRequest(invocation) },
    ]
}
