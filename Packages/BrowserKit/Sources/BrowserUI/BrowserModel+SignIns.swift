import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Sign-ins the user shares with agents: chosen sites' cookies, copied from the user's profile
/// into the agent profile. Nothing is shared by default, and only the user can add or remove a
/// site (those commands aren't available to agents). Results never hold cookie values.
extension BrowserModel {
    func runSignInCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .agentsShareSignIn:
            let site = try signInSite(invocation)
            let source = try invocation.string("profile").map { try findProfile($0) } ?? activeProfile
            guard source.id != profiles.agentProfileID else {
                throw CommandError.unavailable("\(source.name) is the agents' own profile. Name the profile you're signed in with.")
            }
            // From another profile's window, a locked profile's sign-ins stay locked (PLK-2).
            guard !lockedTargets.contains(.profile(source.id)) else {
                throw CommandError.unavailable("\(source.name) is locked. Unlock it first.")
            }
            sharedSignIns.share(site, from: source.id)
            guard profiles.agentProfileID != nil else {
                return CommandResult("\(site) is shared from \(source.name). Agents work in the active profile for now; the sign-in is copied once they have a profile of their own.")
            }
            await syncSignIns()
            return CommandResult("Agents can now use your \(site) sign-in from \(source.name).")
        case .agentsUnshareSignIn:
            let site = try signInSite(invocation)
            guard sharedSignIns.unshare(site) != nil else { throw CommandError.unavailable("\(site) isn't shared with agents.") }
            if let agentID = profiles.agentProfileID {
                let remaining = sharedSignIns
                await SignInCookies.remove(from: session(for: agentID).dataStore) { domain in
                    SharedSignIns.cookieDomain(domain, isCoveredBy: site) && remaining.entry(forCookieDomain: domain) == nil
                }
                await syncSignIns()
            }
            return CommandResult("Agents can no longer use your \(site) sign-in.")
        case .agentsSyncSignIns:
            guard profiles.agentProfileID != nil else {
                throw CommandError.unavailable("Agents work in the active profile, with all its sign-ins. Give them a profile of their own first (agents.profile).")
            }
            guard !sharedSignIns.isEmpty else {
                throw CommandError.unavailable("No sign-ins are shared with agents. Share one with agents.shareSignIn.")
            }
            let result = await syncSignIns() ?? (copied: 0, removed: 0)
            return CommandResult("Copied \(result.copied) cookies for \(sharedSignIns.sites.count) shared sites; removed \(result.removed) old ones.")
        default:
            return try .json(sharedSignInInfos)
        }
    }

    /// Copies the shared sites' cookies into the agent profile, and drops the ones the user's
    /// profile no longer has. Nil when agents have no profile of their own or nothing is shared.
    @discardableResult
    func syncSignIns() async -> (copied: Int, removed: Int)? {
        guard let agentID = profiles.agentProfileID, !sharedSignIns.isEmpty else { return nil }
        var sources: [UUID: WKWebsiteDataStore] = [:]
        for id in sharedSignIns.sourceProfiles(excluding: agentID) where profiles.profile(id) != nil {
            sources[id] = session(for: id).dataStore
        }
        let shared = sharedSignIns
        return await SignInCookies.sync(from: sources, to: session(for: agentID).dataStore) { domain in
            guard let id = shared.sourceProfile(forCookieDomain: domain), id != agentID else { return nil }
            return id
        }
    }

    /// The site a command names, or the current page's site.
    private func signInSite(_ invocation: CommandInvocation) throws -> String {
        if let raw = invocation.string("site") {
            guard let site = SharedSignIns.normalize(raw) else { throw CommandError.invalidValue("site", raw) }
            return site
        }
        guard let url = tabs.selected?.url, let host = SiteProfileRules.site(for: url), let site = SharedSignIns.normalize(host) else {
            throw CommandError.unavailable("Open a website first, or name a site.")
        }
        return site
    }

    var sharedSignInInfos: [SharedSignInInfo] {
        sharedSignIns.sites.map { entry in
            SharedSignInInfo(site: entry.site, profileID: entry.profileID, profileName: profiles.profile(entry.profileID)?.name)
        }
    }
}

/// What `agents.sharedSignIns` returns: sites and profiles, never cookies.
struct SharedSignInInfo: Encodable {
    var site: String
    /// The profile the sign-in is copied from.
    var profileID: UUID
    var profileName: String?
}

extension BrowserModel {
    static let signInCommands = [
        CommandRunner([.agentsShareSignIn, .agentsUnshareSignIn, .agentsSharedSignIns, .agentsSyncSignIns]) { model, invocation, _ in try await model.runSignInCommand(invocation) },
    ]
}
