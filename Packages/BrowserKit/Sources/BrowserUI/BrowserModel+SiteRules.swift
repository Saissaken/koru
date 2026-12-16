import BrowserCore
import Foundation

/// Sites that always open in one profile: from links, typed addresses and other apps.
extension BrowserModel {
    /// Lets a profile's pages send clicked links to the profile a rule names.
    /// Agents' tabs never switch the user's profile.
    func connectRouting(_ session: ProfileSession) {
        let profileID = session.profileID
        session.routeLink = { [weak self] url, tab in
            guard let self, !agent.tabs.contains(tab) else { return false }
            return openInRuleProfile(url, from: profileID)
        }
    }

    /// The profile a rule sends `url` to, when it isn't `current`.
    public func ruleProfile(for url: URL, from current: Profile.ID? = nil) -> Profile.ID? {
        siteRules.profile(for: url, current: current ?? profiles.activeID, existing: Set(profiles.profiles.map(\.id)))
    }

    /// Opens `url` in a new tab of the profile a rule names and shows that profile. False when no rule applies.
    @discardableResult
    func openInRuleProfile(_ url: URL, from current: Profile.ID? = nil) -> Bool {
        guard let target = ruleProfile(for: url, from: current) else { return false }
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

    func findProfile(_ key: String) throws -> Profile {
        guard let profile = profiles.profiles.first(where: {
            $0.id.uuidString == key || $0.name.localizedCaseInsensitiveCompare(key) == .orderedSame
        }) else { throw CommandError.invalidValue("profile", key) }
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
        }
    }
}

struct SiteRuleInfo: Encodable {
    var site: String
    var profileID: UUID
    /// Nil when the profile was deleted; the rule is then ignored.
    var profileName: String?
}
