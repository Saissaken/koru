import BrowserCore
import Foundation

/// Sites that always open in one profile: from links, typed addresses and other apps.
extension BrowserModel {
    /// Lets a profile's pages send clicked links to the profile a rule names.
    /// Agents' tabs, and the agents' own profile, never switch the user's profile.
    func connectRouting(_ session: ProfileSession) {
        let profileID = session.profileID
        session.routeLink = { [weak self] url, tab in
            guard let self, !agents.activity.tabs.contains(tab), profiles.agentProfileID != profileID else { return false }
            return openInRuleProfile(url, from: profileID)
        }
    }

    /// The profile a rule sends `url` to, when it isn't `current`. `app` is the bundle id of the
    /// app that handed the link over, for app rules.
    public func ruleProfile(for url: URL, from current: Profile.ID? = nil, app: String? = nil) -> Profile.ID? {
        siteRules.profile(for: url, fromApp: app, current: current ?? profiles.activeID, existing: Set(profiles.profiles.map(\.id)))
    }

    /// Opens `url` in a new tab of the profile a rule names and shows that profile. False when no rule applies.
    @discardableResult
    func openInRuleProfile(_ url: URL, from current: Profile.ID? = nil, app: String? = nil) -> Bool {
        guard let target = ruleProfile(for: url, from: current, app: app) else { return false }
        switchProfile(to: target)
        session.open(url, inNewTab: true)
        return true
    }

    /// The site a command names, or the current page's site.
    private func ruleSite(_ invocation: CommandInvocation) throws -> String {
        if let raw = invocation.string("site") {
            guard let site = SiteProfileRules.normalize(raw) else { throw CommandError.invalidValue("site", raw) }
            return site
        }
        guard let url = tabs.selected?.url, let site = SiteProfileRules.site(for: url) else {
            throw CommandError.unavailable("Open a website first, or name a site.")
        }
        return site
    }

    /// The app a command names, or the app that sent the last link.
    private func ruleApp(_ invocation: CommandInvocation) throws -> LinkSource {
        guard let name = invocation.string("app") else {
            guard let last = LinkSource.last else { throw CommandError.unavailable("Name an app, or open a link from it first.") }
            return last
        }
        if let known = siteRules.appRule(for: name) { return LinkSource(bundleID: known.bundleID, name: known.name) }
        guard let app = LinkSource.find(name) else { throw CommandError.invalidValue("app", name) }
        return app
    }

    func findProfile(_ key: String) throws -> Profile {
        guard let profile = profiles.find(key) else { throw CommandError.invalidValue("profile", key) }
        return profile
    }

    func runSiteRuleCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .sitesSetProfile:
            let profile = try findProfile(invocation.string("profile") ?? "")
            let site = try ruleSite(invocation)
            siteRules.set(site, to: profile.id)
            return CommandResult("\(site) now always opens in \(profile.name).")
        case .sitesClearProfile:
            let site = try ruleSite(invocation)
            guard siteRules.remove(site) != nil else { throw CommandError.unavailable("\(site) has no profile rule.") }
            return CommandResult("\(site) opens wherever you are now.")
        case .sitesSetProfileForApp:
            let profile = try findProfile(invocation.string("profile") ?? "")
            let app = try ruleApp(invocation)
            siteRules.setApp(app.bundleID, name: app.name, to: profile.id)
            return CommandResult("Links from \(app.name) now open in \(profile.name).")
        case .sitesClearProfileForApp:
            let name = invocation.string("app") ?? ""
            let rule = siteRules.removeApp(name) ?? LinkSource.find(name).flatMap { siteRules.removeApp($0.bundleID) }
            guard let rule else { throw CommandError.unavailable("\(name) has no profile rule.") }
            return CommandResult("Links from \(rule.name) open wherever you are now.")
        default:
            return try .json(siteRuleInfos)
        }
    }

    /// Sets or removes a rule from Settings. A nil profile removes it.
    public func setSiteRule(_ site: String, profile: Profile.ID?) {
        if let profile { siteRules.set(site, to: profile) } else { siteRules.remove(site) }
    }

    var siteRuleInfos: [SiteRuleInfo] {
        siteRules.rules.map { rule in
            SiteRuleInfo(site: rule.site, profileID: rule.profileID, profileName: profiles.profile(rule.profileID)?.name)
        } + siteRules.apps.map { rule in
            SiteRuleInfo(app: rule.bundleID, appName: rule.name, profileID: rule.profileID, profileName: profiles.profile(rule.profileID)?.name)
        }
    }
}

/// A site's rule (`site`) or an app's (`app`, its bundle id, and `appName`).
struct SiteRuleInfo: Encodable {
    var site: String?
    var app: String?
    var appName: String?
    var profileID: UUID
    /// Nil when the profile was deleted; the rule is then ignored.
    var profileName: String?
}

extension BrowserModel {
    static let siteRuleCommands = [
        CommandRunner([.sitesSetProfile, .sitesClearProfile, .sitesList, .sitesSetProfileForApp, .sitesClearProfileForApp]) { model, invocation, _ in try model.runSiteRuleCommand(invocation) },
    ]
}
