import BrowserCore
import Foundation

/// Estimates which requests the ad blocker blocked. WebKit doesn't report its content-rule blocks,
/// so the AdBlock feature collects the addresses a page asks for and checks them here.
///
/// Only the simplest and most common filters count: `||host^` and `||host^$third-party` without
/// other options, plus `@@||host^` exceptions and `@@||site^$document`. Each check is a few set
/// lookups, never a regular expression. The count is an estimate: path filters are left out.
public struct BlockedRequestMatcher: Codable, Hashable, Sendable {
    /// Hosts blocked on every page (with their subdomains).
    public private(set) var hosts: Set<String> = []
    /// Hosts blocked only when the page is on another site.
    public private(set) var thirdPartyHosts: Set<String> = []
    /// Hosts an exception lets through.
    public private(set) var exceptionHosts: Set<String> = []
    /// Sites where the lists turn blocking off (`$document` exceptions).
    public private(set) var allowedPageSites: Set<String> = []

    public init() {}

    public init(_ outputs: [FilterListConverter.Output]) {
        for output in outputs {
            for rule in output.blocking where rule.action.type == "block" {
                let trigger = rule.trigger
                guard Self.isPlain(trigger), let host = Self.host(fromFilter: trigger.urlFilter) else { continue }
                if trigger.loadType == nil {
                    hosts.insert(host)
                } else if trigger.loadType == ["third-party"] {
                    thirdPartyHosts.insert(host)
                }
            }
            for rule in output.exceptions where rule.action.type == "ignore-previous-rules" {
                let trigger = rule.trigger
                if trigger.urlFilter == ".*", let domains = trigger.ifDomain, trigger.unlessDomain == nil,
                   trigger.resourceType == nil, trigger.loadType == nil, trigger.loadContext == nil {
                    for domain in domains {
                        let site = domain.hasPrefix("*") ? String(domain.dropFirst()) : domain
                        if !site.isEmpty { allowedPageSites.insert(site) }
                    }
                } else if Self.isPlain(trigger), trigger.loadType == nil, let host = Self.host(fromFilter: trigger.urlFilter) {
                    exceptionHosts.insert(host)
                }
            }
        }
    }

    public var isEmpty: Bool { hosts.isEmpty && thirdPartyHosts.isEmpty }

    /// How many of these addresses, asked for by a page on `pageHost`, the lists block.
    public func blockedCount(of urls: some Sequence<String>, onPage pageHost: String) -> Int {
        let page = Self.normalizedHost(pageHost)
        if !page.isEmpty, Self.matches(page, in: allowedPageSites) { return 0 }
        var count = 0
        for text in urls {
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
                  ["http", "https", "ws", "wss"].contains(scheme), let host = url.host else { continue }
            if blocks(host: Self.normalizedHost(host), onPage: page) { count += 1 }
        }
        return count
    }

    func blocks(host: String, onPage page: String) -> Bool {
        guard !host.isEmpty, !Self.matches(host, in: exceptionHosts) else { return false }
        if Self.matches(host, in: hosts) { return true }
        if !thirdPartyHosts.isEmpty, Self.isThirdParty(host, page: page), Self.matches(host, in: thirdPartyHosts) { return true }
        return false
    }

    // MARK: - Helpers

    /// A rule with no condition but its address: no domains, types or frame limits.
    static func isPlain(_ trigger: ContentBlockerRule.Trigger) -> Bool {
        trigger.ifDomain == nil && trigger.unlessDomain == nil && trigger.resourceType == nil
            && trigger.loadContext == nil && trigger.urlFilterIsCaseSensitive != true
    }

    /// The host in a converted `||host^` or `||host` filter; nil for any other filter.
    static func host(fromFilter filter: String) -> String? {
        guard filter.hasPrefix(FilterListConverter.domainAnchor) else { return nil }
        var rest = Substring(filter.dropFirst(FilterListConverter.domainAnchor.count))
        if rest.hasSuffix("[/:]") { rest = rest.dropLast(4) }
        let host = rest.replacingOccurrences(of: #"\."#, with: ".")
        return FilterListConverter.plainDomain(Substring(host))
    }

    /// True when the host or one of its parent domains is in the set.
    static func matches(_ host: String, in set: Set<String>) -> Bool {
        guard !set.isEmpty else { return false }
        var candidate = Substring(host)
        while true {
            if set.contains(String(candidate)) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = candidate[candidate.index(after: dot)...]
        }
    }

    static func normalizedHost(_ host: String) -> String {
        var host = host.lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        return host
    }

    /// The site a host belongs to, roughly: its last two labels, or three for `co.uk`-like endings.
    static func siteOf(_ host: String) -> String {
        let labels = host.split(separator: ".")
        guard labels.count > 2 else { return host }
        let keep = labels[labels.count - 1].count == 2 && labels[labels.count - 2].count <= 3 ? 3 : 2
        return labels.suffix(keep).joined(separator: ".")
    }

    /// Whether a request to `host` from a page on `page` goes to another site. Unknown pages count as other sites.
    static func isThirdParty(_ host: String, page: String) -> Bool {
        guard !page.isEmpty else { return true }
        return siteOf(host) != siteOf(page)
    }
}
