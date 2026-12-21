import Foundation
import Testing
@testable import BrowserCore

extension FuzzTests {
    /// Addresses people type and pages link to: what opens, how it's labeled, what Koru reloads itself.
    @Suite struct FuzzAddressTests {
        static let explicitSchemes = ["http://", "https://", "file://", "about:", "data:"]

        /// The host the text names before any path, port or user info, as the address bar reads it.
        static func typedHost(_ text: String) -> String {
            String(text.prefix { !"/?#".contains($0) }.split(separator: ":", maxSplits: 1).first ?? "").lowercased()
        }

        static func isPlainHost(_ host: String) -> Bool {
            !host.isEmpty && host.utf8.allSatisfy { ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x2D }
        }

        @Test func typedTextOpensOnlyWhatItSays() {
            let corpus = FuzzCorpus.strings + FuzzCorpus.hosts + [
                "<javascript:alert(1)>", "\"data:text/html,x\"", "localhost:@attacker.example", "1.2.3.4:x@attacker.example",
                "example.com:@attacker.example/", "x.local@attacker.example", "AT&T", "c++ and c#", "100% sure", "a=b&c=d",
            ]
            Fuzz.run("AddressInput", corpus: corpus, generate: { gen -> String in
                let parts = [gen.pick(FuzzCorpus.schemes + ["", "", ""]), gen.host(), gen.pick(["", "/", ":8080", "@" + gen.host(), "/" + gen.word()]), gen.text(parts: 0...2)]
                let typed = parts.prefix(gen.int(1...4)).joined()
                return gen.chance(20) ? gen.pick(["<", "\"", "\u{201C}", " "]) + typed + gen.pick([">", "\"", "\u{201D}", "\n"]) : typed
            }, check: { raw, check in
                let trimmed = raw.trimmingCharacters(in: AddressInput.blank)
                let candidates = [trimmed, AddressInput.unwrapped(trimmed)]
                let explicit = candidates.contains { text in Self.explicitSchemes.contains { text.lowercased().hasPrefix($0) } }
                switch AddressInput.resolve(raw) {
                case nil:
                    check.require(trimmed.isEmpty, "nothing for non-empty text")
                case .search(let query)?:
                    check.require(!query.isEmpty, "an empty search")
                    let url = SearchEngine.google.url(for: query)
                    let sent = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == "q" }?.value
                    check.require(url?.host == "www.google.com" && sent == query, "the search sent \(String(describing: sent)) to \(String(describing: url))")
                case .url(let url)?:
                    let scheme = url.scheme?.lowercased() ?? ""
                    if explicit {
                        check.require(["http", "https", "file", "about", "data"].contains(scheme), "typed a scheme, got \(scheme)")
                    } else {
                        check.require(scheme == "http" || scheme == "https", "text without a scheme opened \(url.absoluteString)")
                        let hosts = candidates.map(Self.typedHost)
                        let opened = url.host?.lowercased() ?? ""
                        check.require(!hosts.allSatisfy(Self.isPlainHost) || hosts.contains(opened), "typed \(hosts), opened \(opened)")
                    }
                }
                // Agents get the same text through the same code, then only web pages.
                if let url = AddressInput.url(for: raw, searchEngine: .duckDuckGo), SiteAddress.isAllowedForAgents(url) {
                    let scheme = url.scheme?.lowercased()
                    check.require(scheme == "http" || scheme == "https" || url.absoluteString.lowercased() == "about:blank", "agents may open \(url.absoluteString)")
                }
            })
        }

        @Test func onlyLoopbackAndLocalNamesSkipTheWarning() {
            Fuzz.run("SiteAddress", corpus: FuzzCorpus.hosts + ["127.0.0.1.nip.io", "127.0.0.1:80", "127.00.0.1", "127.0.0.256", "127...1"], generate: { gen in
                gen.chance(30) ? "127." + gen.host() : gen.host()
            }, check: { host, check in
                let name = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let quad = name.split(separator: ".", omittingEmptySubsequences: false)
                let isLoopbackQuad = quad.count == 4 && quad[0] == "127" && quad.allSatisfy { $0.allSatisfy(\.isASCII) && UInt8($0) != nil }
                let named = name == "localhost" || name.hasSuffix(".localhost") || name.hasSuffix(".local") || name == "::1"
                check.require(!SiteAddress.isLocalHost(host) || named || isLoopbackQuad, "\(host) passes as this Mac")
                if SiteAddress.isLocalHost(host) { check.require(HTTPSUpgrade.isLocal(host), "local for the lock, not for HTTPS first") }
                let site = SiteAddress.site(of: host)
                check.require(SiteAddress.site(of: site) == site, "site of \(host) is \(site), whose site is \(SiteAddress.site(of: site))")
                if let url = URL(string: "http://\(host)/"), url.host != nil, !SiteAddress.isLocalHost(url.host) {
                    let security = ConnectionSecurity.evaluate(url: url, hasOnlySecureContent: true, certificateProblem: nil)
                    check.require(security == .notSecure, "plain HTTP to \(host) shows \(security)")
                }
            })
        }

        @Test func koruReloadsOnlySameSiteNavigations() {
            let tenants = ["github.io", "co.uk", "com.ar", "vercel.app", "pages.dev"]
            Fuzz.run("NavigationReissue", generate: { gen -> [String] in
                if gen.chance(30) {
                    let suffix = gen.pick(tenants)
                    return ["https://\(gen.word().lowercased()).\(suffix)/", "https://victim.\(suffix)/?utm_source=x"]
                }
                let schemes = ["http://", "https://", "HTTPS://", "ftp://", "file://"]
                return [gen.urlString(schemes: schemes), gen.urlString(schemes: schemes)]
            }, check: { pair, check in
                guard let from = URL(string: pair[0]), let to = URL(string: pair[1]) else { return }
                let allowed = NavigationReissue.allowed(to: to, from: from, startedByKoru: false)
                check.require(NavigationReissue.allowed(to: to, from: from, startedByKoru: true), "Koru's own load refused")
                check.require(allowed == NavigationReissue.allowed(to: from, from: to, startedByKoru: false), "one way only")
                guard allowed else { return }
                let hosts = [from.host, to.host].map { SiteAddress.site(of: $0 ?? "") }
                check.require(from.scheme?.lowercased() == to.scheme?.lowercased(), "reloads across schemes")
                check.require(from.host != nil && to.host != nil && hosts[0] == hosts[1], "reloads across sites \(hosts)")
                let fromHost = from.host?.lowercased() ?? "", toHost = to.host?.lowercased() ?? ""
                let labels = { (host: String) in host.split(separator: ".").count }
                for suffix in tenants where fromHost.hasSuffix("." + suffix) && toHost.hasSuffix("." + suffix) && labels(fromHost) == labels(suffix) + 1 && labels(toHost) == labels(fromHost) {
                    check.require(fromHost == toHost, "\(fromHost) and \(toHost) are different sites under \(suffix)")
                }
            })
        }

        @Test func httpsFirstKeepsTheAddress() {
            Fuzz.run("HTTPSUpgrade", generate: { gen in gen.urlString(schemes: ["http://", "HTTP://", "https://", "http:", "ftp://"]) }, check: { text, check in
                guard let url = URL(string: text) else { return }
                guard let secure = HTTPSUpgrade.upgraded(url) else {
                    let host = url.host?.lowercased() ?? ""
                    var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
                    parts?.scheme = "https"
                    parts?.port = nil
                    let shouldUpgrade = url.scheme?.lowercased() == "http" && !host.isEmpty && (url.port ?? 80) == 80 && !HTTPSUpgrade.isLocal(host)
                    // Foundation may rewrite a host it can't parse; then the address loads as it is.
                    let keepsHost = parts?.url.map { $0.host?.lowercased() == host } ?? false
                    check.require(!shouldUpgrade || !keepsHost, "didn't upgrade")
                    return
                }
                let before = URLComponents(url: url, resolvingAgainstBaseURL: false), after = URLComponents(url: secure, resolvingAgainstBaseURL: false)
                check.require(secure.scheme == "https" && after?.port == nil, "upgraded to \(secure.absoluteString)")
                check.require(url.host?.lowercased() == secure.host?.lowercased() && !SiteAddress.isLocalHost(url.host), "changed or local host")
                check.require(before?.percentEncodedPath == after?.percentEncodedPath && before?.percentEncodedQuery == after?.percentEncodedQuery
                    && before?.percentEncodedFragment == after?.percentEncodedFragment && before?.percentEncodedUser == after?.percentEncodedUser,
                    "changed more than the scheme: \(secure.absoluteString)")
                check.require(HTTPSUpgrade.upgraded(secure) == nil, "upgraded twice")
            })
        }

        @Test func trackingParametersComeOffAndNothingElse() {
            Fuzz.run("LinkTracking", generate: { gen in gen.urlString(schemes: ["https://", "http://", "HTTPS://", "ftp://", "about:"]) }, check: { text, check in
                guard let url = URL(string: text), let clean = LinkTracking.stripped(url) else { return }
                let before = URLComponents(url: url, resolvingAgainstBaseURL: false), after = URLComponents(url: clean, resolvingAgainstBaseURL: false)
                let pairs = { (items: [URLQueryItem]?) in (items ?? []).map { [$0.name, $0.value ?? "\u{0}"] } }
                let isTracking = { (item: URLQueryItem) in LinkTracking.isTracking(item.name.removingPercentEncoding ?? item.name) }
                // The empty pieces of "&&" go with the tracking ones.
                let isKept = { (item: URLQueryItem) in !isTracking(item) && (!item.name.isEmpty || item.value != nil) }
                check.require(["http", "https"].contains(url.scheme?.lowercased() ?? ""), "stripped a \(url.scheme ?? "") address")
                check.require(!(after?.percentEncodedQueryItems ?? []).contains(where: isTracking), "tracking left in \(clean.absoluteString)")
                check.require(pairs(after?.percentEncodedQueryItems) == pairs(before?.percentEncodedQueryItems?.filter(isKept)), "other parameters changed")
                check.require(before?.percentEncodedHost == after?.percentEncodedHost && before?.percentEncodedPath == after?.percentEncodedPath
                    && before?.percentEncodedFragment == after?.percentEncodedFragment && url.scheme == clean.scheme, "changed more than the query")
                check.require(LinkTracking.stripped(clean) == nil, "stripped twice")
            })
        }

        @Test func allowedSitesStayPlainHosts() {
            Fuzz.run("AdBlockSites", generate: { gen in gen.chance(50) ? gen.urlString() : gen.host() }, check: { text, check in
                guard let site = AdBlockSites.normalize(text) else { return }
                check.require(Self.isPlainHost(site) && !site.hasPrefix(".") && !site.hasSuffix(".") && !site.contains(".."), "stored \(site.debugDescription)")
                var sites = AdBlockSites()
                sites.setAllowed(text, true)
                check.require(sites.allowed == [site], "allowing \(text) stored \(sites.allowed)")
                check.require(site.hasPrefix("www.") || (sites.isAllowed(site) && sites.isAllowed("www." + site)), "allowing \(text) didn't allow \(site)")
                check.require(!sites.isAllowed("q" + site), "allowing \(site) allowed q\(site)")
            })
        }
    }
}
