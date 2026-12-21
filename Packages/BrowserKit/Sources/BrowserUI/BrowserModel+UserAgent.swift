import BrowserCore
import Foundation
import WebEngine

/// Which browser Koru tells sites it is: Safari by default, Chrome or Firefox where a site insists.
extension BrowserModel {
    struct UserAgentStatus: Encodable {
        struct SiteChoice: Encodable {
            var site: String
            var identity: String
        }

        var defaultIdentity: String
        var safariVersion: String
        var currentSite: String?
        var currentIdentity: String
        var userAgent: String
        var sites: [SiteChoice]
    }

    /// Whether a tab has a live page, or is asleep. For checks and diagnostics.
    public func isAwake(_ id: Tab.ID) -> Bool { session.isAwake(id) }

    /// The site of the current page, as rules store it. For an agent, its own tab's.
    var currentSite: String? { commandPageURL.flatMap(AdBlockSites.site(for:)) }

    var userAgentStatus: UserAgentStatus {
        // An agent asking gets its own tab's page, never the user's (or a private window's).
        let url = commandPageURL
        let rules = settings.userAgents
        return UserAgentStatus(
            defaultIdentity: rules.defaultIdentity.rawValue,
            safariVersion: WebEngine.safariVersion,
            currentSite: currentSite,
            currentIdentity: rules.identity(for: url).rawValue,
            userAgent: WebEngine.userAgent(for: url),
            sites: rules.sites.keys.sorted().map { UserAgentStatus.SiteChoice(site: $0, identity: rules.sites[$0]?.rawValue ?? "") }
        )
    }

    func runUserAgent(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .userAgentStatus:
            return try .json(userAgentStatus)
        case .userAgentSet:
            let key = invocation.string("identity") ?? ""
            guard let identity = BrowserIdentity(rawValue: key.lowercased()) else { throw CommandError.invalidValue("browser", key) }
            settings.userAgents.defaultIdentity = identity
            reloadForNewIdentity(changedSite: nil)
        case .userAgentSetForSite:
            let key = (invocation.string("identity") ?? "").lowercased()
            let identity = BrowserIdentity(rawValue: key)
            guard identity != nil || key == "default" else { throw CommandError.invalidValue("browser", key) }
            guard let site = invocation.string("site") ?? currentSite else { throw CommandError.unavailable("Open a website first, or name a site.") }
            guard let stored = settings.userAgents.set(identity, for: site) else { throw CommandError.invalidValue("site", site) }
            reloadForNewIdentity(changedSite: stored)
            return try .json(userAgentStatus)
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return try .json(userAgentStatus)
    }

    /// Sites read the user agent when a page loads, so the current page reloads to see the change.
    private func reloadForNewIdentity(changedSite: String?) {
        guard let url = tabs.selected?.url, let page = selectedPage else { return }
        if let changedSite, AdBlockSites.site(for: url).map({ $0 == changedSite || $0.hasSuffix("." + changedSite) }) != true { return }
        page.load(url)
    }

    /// Command bar lines: the other browsers to present as, everywhere or on this site.
    func userAgentChoices(for id: CommandID) -> [CommandChoice] {
        let rules = settings.userAgents
        switch id {
        case .userAgentSet:
            return BrowserIdentity.allCases.filter { $0 != rules.defaultIdentity }.map { identity in
                CommandChoice(.string(identity.rawValue), title: String(localized: "Present as \(identity.displayName) Everywhere"),
                              keywords: [identity.displayName])
            }
        case .userAgentSetForSite:
            guard let site = currentSite else { return [] }
            let current = rules.identity(for: tabs.selected?.url)
            var choices = BrowserIdentity.allCases.filter { $0 != current }.map { identity in
                CommandChoice(.string(identity.rawValue), title: String(localized: "Present as \(identity.displayName) on \(site)"),
                              keywords: [identity.displayName, site])
            }
            if rules.rule(for: site) != nil {
                choices.append(CommandChoice(.string("default"), title: String(localized: "Use Default Browser Identity on \(site)"), keywords: [site]))
            }
            return choices
        default:
            return []
        }
    }
}

extension BrowserModel {
    static let userAgentCommands = [
        CommandRunner([.userAgentStatus, .userAgentSet, .userAgentSetForSite]) { model, invocation, _ in try await model.runUserAgent(invocation) },
    ]
}
