import Foundation

// Ad blocking without WebKit: filter lists in Adblock Plus syntax (EasyList) become WebKit
// content blocker JSON here, so the conversion is tested on Linux. The AdBlock feature downloads
// the lists, compiles the JSON into WKContentRuleLists and stores the allowed sites.

/// One WebKit content blocker rule, encoded in WebKit's JSON format.
public struct ContentBlockerRule: Codable, Hashable, Sendable {
    public struct Trigger: Codable, Hashable, Sendable {
        public var urlFilter: String
        public var urlFilterIsCaseSensitive: Bool?
        public var ifDomain: [String]?
        public var unlessDomain: [String]?
        public var resourceType: [String]?
        public var loadType: [String]?
        public var loadContext: [String]?

        public init(
            urlFilter: String,
            urlFilterIsCaseSensitive: Bool? = nil,
            ifDomain: [String]? = nil,
            unlessDomain: [String]? = nil,
            resourceType: [String]? = nil,
            loadType: [String]? = nil,
            loadContext: [String]? = nil
        ) {
            self.urlFilter = urlFilter
            self.urlFilterIsCaseSensitive = urlFilterIsCaseSensitive
            self.ifDomain = ifDomain
            self.unlessDomain = unlessDomain
            self.resourceType = resourceType
            self.loadType = loadType
            self.loadContext = loadContext
        }

        private enum CodingKeys: String, CodingKey {
            case urlFilter = "url-filter"
            case urlFilterIsCaseSensitive = "url-filter-is-case-sensitive"
            case ifDomain = "if-domain"
            case unlessDomain = "unless-domain"
            case resourceType = "resource-type"
            case loadType = "load-type"
            case loadContext = "load-context"
        }
    }

    public struct Action: Codable, Hashable, Sendable {
        /// "block", "css-display-none" or "ignore-previous-rules".
        public var type: String
        public var selector: String?

        public init(type: String, selector: String? = nil) {
            self.type = type
            self.selector = selector
        }

        public static let block = Action(type: "block")
        public static let ignorePreviousRules = Action(type: "ignore-previous-rules")
        public static func hide(_ selector: String) -> Action { Action(type: "css-display-none", selector: selector) }
    }

    public var trigger: Trigger
    public var action: Action

    public init(trigger: Trigger, action: Action) {
        self.trigger = trigger
        self.action = action
    }
}

/// A filter list Koru downloads. Not bundled: the lists have their own licenses.
public struct FilterListSource: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var url: URL

    public init(id: String, name: String, url: URL) {
        self.id = id
        self.name = name
        self.url = url
    }

    public static let builtIn: [FilterListSource] = [
        FilterListSource(id: "easylist", name: "EasyList", url: URL(string: "https://easylist.to/easylist/easylist.txt")!),
        FilterListSource(id: "easyprivacy", name: "EasyPrivacy", url: URL(string: "https://easylist.to/easylist/easyprivacy.txt")!),
    ]
}

/// Converts Adblock Plus syntax (EasyList) to WebKit rules.
public enum FilterListConverter {
    public struct Output: Hashable, Sendable {
        /// Block and css-display-none rules.
        public var blocking: [ContentBlockerRule]
        /// Ignore-previous-rules rules from `@@` lines.
        public var exceptions: [ContentBlockerRule]
        /// Lines with syntax WebKit can't express.
        public var skipped: Int

        public init(blocking: [ContentBlockerRule] = [], exceptions: [ContentBlockerRule] = [], skipped: Int = 0) {
            self.blocking = blocking
            self.exceptions = exceptions
            self.skipped = skipped
        }
    }

    /// Changes when the same list converts to different rules, so compiled rules from an older
    /// version are built again at launch. 2: generic hiding only for class or id selectors.
    public static let version = 2

    /// Generic hiding rules with the same trigger are joined into one rule of up to this many selectors.
    public static let maxSelectorsPerRule = 250

    /// What `||` becomes: any scheme, then the domain or one of its subdomains.
    static let domainAnchor = #"^[^:]+://+([^:/]+\.)?"#
    /// What `^` becomes in the middle of a pattern: one separator character.
    static let separator = "[/:?=&]"

    public static func convert(_ text: String) -> Output {
        var blocking: [ContentBlockerRule] = []
        var exceptions: [ContentBlockerRule] = []
        var seen = Set<ContentBlockerRule>()
        var skipped = 0
        var hiding: [HidingRule] = []
        var seenHiding = Set<HidingRule>()
        var hidingExceptions: [String: HidingException] = [:]

        for rawLine in text.split(whereSeparator: { $0.isNewline }) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("!") || (line.hasPrefix("[") && line.hasSuffix("]")) { continue }
            if line == "#" || line.hasPrefix("# ") { continue } // Hosts-file style comment.
            guard line.utf8.allSatisfy({ $0 < 0x80 }) else { skipped += 1; continue }

            if let cosmetic = cosmeticParts(line) {
                switch parseCosmetic(cosmetic) {
                case .skip:
                    skipped += 1
                case .ignore:
                    break
                case .hide(let rule):
                    if seenHiding.insert(rule).inserted { hiding.append(rule) }
                case .exception(let selector, let domains):
                    var entry = hidingExceptions[selector] ?? HidingException()
                    if domains.isEmpty { entry.everywhere = true } else { entry.domains.append(contentsOf: domains) }
                    hidingExceptions[selector] = entry
                }
                continue
            }

            switch parseNetwork(line) {
            case .skip:
                skipped += 1
            case .block(let rules):
                for rule in rules where seen.insert(rule).inserted { blocking.append(rule) }
            case .exception(let rules):
                for rule in rules where seen.insert(rule).inserted { exceptions.append(rule) }
            }
        }

        blocking.append(contentsOf: hidingRules(hiding, exceptions: hidingExceptions))
        return Output(blocking: blocking, exceptions: exceptions, skipped: skipped)
    }

    // MARK: - Cosmetic filters

    struct HidingRule: Hashable {
        var selector: String
        var trigger: ContentBlockerRule.Trigger
    }

    struct HidingException {
        var everywhere = false
        var domains: [String] = []
    }

    enum CosmeticResult {
        case hide(HidingRule)
        case exception(selector: String, domains: [String])
        case ignore
        case skip
    }

    struct CosmeticParts {
        var domains: Substring
        var marker: String
        var selector: Substring
    }

    static let cosmeticMarkers = ["#@?#", "#@$#", "#@%#", "#@#", "##", "#?#", "#$#", "#%#"]

    static let unsupportedSelectorTokens = [
        ":-abp-", ":has-text(", ":contains(", ":xpath(", ":matches-", ":upward(", ":remove(", ":style(",
        ":min-text-length(", ":watch-attr(", ":has(", ":is(", ":nth-ancestor(", ":remove-attr(",
        ":remove-class(", ":others(", ":if(", ":if-not(", "[-ext-",
    ]

    /// Splits `domains##selector` (or another cosmetic marker). nil for network filters.
    static func cosmeticParts(_ line: String) -> CosmeticParts? {
        var index = line.startIndex
        while let hash = line[index...].firstIndex(of: "#") {
            let rest = line[hash...]
            for marker in cosmeticMarkers where rest.hasPrefix(marker) {
                let selectorStart = line.index(hash, offsetBy: marker.count)
                return CosmeticParts(domains: line[..<hash], marker: marker, selector: line[selectorStart...])
            }
            index = line.index(after: hash)
        }
        return nil
    }

    static func parseCosmetic(_ parts: CosmeticParts) -> CosmeticResult {
        guard parts.marker == "##" || parts.marker == "#@#" else { return .skip }
        let selector = parts.selector.trimmingCharacters(in: .whitespaces)
        guard isSupportedSelector(selector), let domains = parseDomains(parts.domains, separator: ",") else { return .skip }

        if parts.marker == "#@#" {
            // Only exceptions that apply to named sites (or everywhere) can be expressed.
            if domains.positive.isEmpty && !domains.negative.isEmpty { return .ignore }
            return .exception(selector: selector, domains: domains.positive)
        }
        // Generic rules apply to every element of every page and frame. WebKit finds the ones keyed
        // by a class or id through a hash; the rest (`a[href*=…]`, `[id^=…]`, `div > span`) are
        // tested against every element on each style change, which made DOM-heavy pages about
        // 30% slower (`app.page.dom`). Those stay only where a list names sites for them.
        if domains.positive.isEmpty && !isKeyedSelector(selector) { return .ignore }
        var trigger = ContentBlockerRule.Trigger(urlFilter: ".*")
        if !domains.positive.isEmpty {
            trigger.ifDomain = domains.positive
        } else if !domains.negative.isEmpty {
            trigger.unlessDomain = domains.negative
        }
        return .hide(HidingRule(selector: selector, trigger: trigger))
    }

    /// True when the element each selector of a list finally matches is named by a class or an id
    /// (`.ad`, `div#banner`, `.top > .ad-slot`), the kind WebKit matches cheaply.
    static func isKeyedSelector(_ selector: String) -> Bool {
        var depth = 0
        var quote: Character?
        var keyed = false
        var compoundIsEmpty = true
        for character in selector {
            if let closing = quote {
                if character == closing { quote = nil }
                continue
            }
            if depth == 0 && " >+~".contains(character) {
                // A combinator starts the next compound selector; only the last one counts.
                if !compoundIsEmpty { keyed = false }
                compoundIsEmpty = true
                continue
            }
            if depth == 0 && character == "," {
                guard keyed else { return false }
                keyed = false
                compoundIsEmpty = true
                continue
            }
            if depth == 0 && (character == "." || character == "#") { keyed = true }
            compoundIsEmpty = false
            switch character {
            case "\"", "'": quote = character
            case "(", "[": depth += 1
            case ")", "]": depth -= 1
            default: break
            }
        }
        return keyed
    }

    static func isSupportedSelector(_ selector: String) -> Bool {
        guard !selector.isEmpty, !selector.hasPrefix("+js("), !selector.hasPrefix("^") else { return false }
        guard !selector.contains("{"), !selector.contains("}") else { return false }
        let lowered = selector.lowercased()
        guard !unsupportedSelectorTokens.contains(where: { lowered.contains($0) }) else { return false }
        // One broken selector would break every selector it is joined with, so check the brackets.
        var parens = 0, brackets = 0
        var quote: Character?
        for character in selector {
            if let closing = quote {
                if character == closing { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "(": parens += 1
            case ")": parens -= 1
            case "[": brackets += 1
            case "]": brackets -= 1
            default: break
            }
            if parens < 0 || brackets < 0 { return false }
        }
        return quote == nil && parens == 0 && brackets == 0
    }

    /// Applies `#@#` exceptions to generic rules, then joins rules with the same trigger.
    static func hidingRules(_ rules: [HidingRule], exceptions: [String: HidingException]) -> [ContentBlockerRule] {
        struct Batch {
            var trigger: ContentBlockerRule.Trigger
            var selectors: [String]
        }
        var batches: [Batch] = []
        var open: [ContentBlockerRule.Trigger: Int] = [:]
        for var rule in rules {
            if rule.trigger.ifDomain == nil, let exception = exceptions[rule.selector] {
                if exception.everywhere { continue }
                var unless = rule.trigger.unlessDomain ?? []
                for domain in exception.domains where !unless.contains(domain) { unless.append(domain) }
                rule.trigger.unlessDomain = unless
            }
            if let index = open[rule.trigger], batches[index].selectors.count < maxSelectorsPerRule {
                batches[index].selectors.append(rule.selector)
            } else {
                open[rule.trigger] = batches.count
                batches.append(Batch(trigger: rule.trigger, selectors: [rule.selector]))
            }
        }
        return batches.map { ContentBlockerRule(trigger: $0.trigger, action: .hide($0.selectors.joined(separator: ", "))) }
    }

    // MARK: - Network filters

    enum NetworkResult {
        case block([ContentBlockerRule])
        case exception([ContentBlockerRule])
        case skip
    }

    /// Adblock Plus content types, in the order WebKit types are emitted.
    static let allTypes = [
        "script", "image", "stylesheet", "font", "media", "xmlhttprequest", "subdocument", "websocket", "ping", "other", "object",
    ]

    static func canonicalType(_ option: String) -> String? {
        switch option {
        case "script", "image", "stylesheet", "font", "media", "xmlhttprequest", "subdocument", "websocket", "ping", "other", "object":
            return option
        case "css": return "stylesheet"
        case "xhr": return "xmlhttprequest"
        case "frame": return "subdocument"
        case "beacon": return "ping"
        case "object-subrequest": return "object"
        default: return nil
        }
    }

    static func webKitType(_ type: String) -> String {
        switch type {
        case "stylesheet": return "style-sheet"
        case "xmlhttprequest": return "raw"
        case "object": return "other"
        default: return type
        }
    }

    static func parseNetwork(_ line: String) -> NetworkResult {
        var body = Substring(line)
        let isException = body.hasPrefix("@@")
        if isException { body = body.dropFirst(2) }

        var pattern = body
        var optionsText: Substring?
        if let dollar = body.lastIndex(of: "$") {
            pattern = body[..<dollar]
            optionsText = body[body.index(after: dollar)...]
        }
        if pattern.count >= 2 && pattern.hasPrefix("/") && pattern.hasSuffix("/") { return .skip } // Regular expression.

        var trigger = ContentBlockerRule.Trigger(urlFilter: "")
        var positiveTypes: [String] = []
        var negativeTypes: [String] = []
        var isDocument = false

        for rawOption in (optionsText ?? "").split(separator: ",") {
            let option = rawOption.trimmingCharacters(in: .whitespaces).lowercased()
            if option.hasPrefix("domain=") {
                guard let domains = parseDomains(option.dropFirst("domain=".count), separator: "|") else { return .skip }
                if !domains.positive.isEmpty {
                    trigger.ifDomain = domains.positive
                } else if !domains.negative.isEmpty {
                    trigger.unlessDomain = domains.negative
                }
                continue
            }
            let negated = option.hasPrefix("~")
            let name = negated ? String(option.dropFirst()) : option
            switch name {
            case "third-party", "3p":
                trigger.loadType = [negated ? "first-party" : "third-party"]
            case "first-party", "1p":
                trigger.loadType = [negated ? "third-party" : "first-party"]
            case "match-case":
                guard !negated else { return .skip }
                trigger.urlFilterIsCaseSensitive = true
            case "important":
                guard !negated else { return .skip }
            case "document", "doc":
                guard !negated else { return .skip }
                isDocument = true
            default:
                guard let type = canonicalType(name) else { return .skip }
                if negated { negativeTypes.append(type) } else { positiveTypes.append(type) }
            }
        }

        if isDocument {
            // `@@||site^$document` turns blocking off on a whole site. Anything else is not expressible.
            guard isException, positiveTypes.isEmpty, negativeTypes.isEmpty, let site = documentSite(pattern) else { return .skip }
            let rule = ContentBlockerRule(trigger: .init(urlFilter: ".*", ifDomain: ["*" + site]), action: .ignorePreviousRules)
            return .exception([rule])
        }

        // Only anchors, wildcards and separators ("^", "*^", "|") match every address, like an empty pattern.
        let matchesAll = pattern.allSatisfy { $0 == "*" || $0 == "^" || $0 == "|" }
        guard let filter = matchesAll ? ".*" : Self.urlFilter(pattern) else { return .skip }
        trigger.urlFilter = filter
        // A filter that matches every request everywhere is a mistake (or "@@" alone); don't apply it.
        if filter == ".*" && trigger.ifDomain == nil && trigger.unlessDomain == nil && trigger.loadType == nil
            && positiveTypes.isEmpty && negativeTypes.isEmpty {
            return .skip
        }

        var types: [String] = []
        if !positiveTypes.isEmpty {
            types = allTypes.filter { positiveTypes.contains($0) && !negativeTypes.contains($0) }
            if types.isEmpty { return .skip }
        } else if !negativeTypes.isEmpty {
            types = allTypes.filter { !negativeTypes.contains($0) }
            if types.isEmpty { return .skip }
        }

        var triggers: [ContentBlockerRule.Trigger] = []
        if types.isEmpty {
            triggers.append(trigger)
        } else {
            var resourceTypes: [String] = []
            for type in types where type != "subdocument" {
                let mapped = webKitType(type)
                if !resourceTypes.contains(mapped) { resourceTypes.append(mapped) }
            }
            if !resourceTypes.isEmpty {
                var typed = trigger
                typed.resourceType = resourceTypes
                triggers.append(typed)
            }
            if types.contains("subdocument") {
                var frames = trigger
                frames.resourceType = ["document"]
                frames.loadContext = ["child-frame"]
                triggers.append(frames)
            }
        }
        let action: ContentBlockerRule.Action = isException ? .ignorePreviousRules : .block
        let rules = triggers.map { ContentBlockerRule(trigger: $0, action: action) }
        return isException ? .exception(rules) : .block(rules)
    }

    /// The site in `||site^`, `||site` or `||site^|`.
    static func documentSite(_ pattern: Substring) -> String? {
        guard pattern.hasPrefix("||") else { return nil }
        var host = pattern.dropFirst(2)
        if host.hasSuffix("|") { host = host.dropLast() }
        if host.hasSuffix("^") { host = host.dropLast() }
        if host.hasSuffix("/") { host = host.dropLast() }
        return plainDomain(host)
    }

    /// Converts an Adblock Plus pattern to WebKit's regular expression subset. nil if it can't.
    static func urlFilter(_ pattern: Substring) -> String? {
        var rest = pattern
        var prefix = ""
        if rest.hasPrefix("||") {
            prefix = domainAnchor
            rest = rest.dropFirst(2)
        } else if rest.hasPrefix("|") {
            prefix = "^"
            rest = rest.dropFirst()
        }
        var endAnchor = false
        if rest.hasSuffix("|") {
            endAnchor = true
            rest = rest.dropLast()
        }
        var trailingSeparator = false
        if rest.hasSuffix("^") {
            trailingSeparator = true
            rest = rest.dropLast()
        }
        if prefix.isEmpty {
            while rest.hasPrefix("*") { rest = rest.dropFirst() }
        }
        if !endAnchor && !trailingSeparator {
            while rest.hasSuffix("*") { rest = rest.dropLast() }
        }

        var body = ""
        var lastWasWildcard = false
        for character in rest {
            switch character {
            case "*":
                if !lastWasWildcard { body += ".*" }
                lastWasWildcard = true
                continue
            case "^":
                body += separator
            case ".", "+", "?", "$", "(", ")", "[", "]", "{", "}", "\\", "|":
                body.append("\\")
                body.append(character)
            default:
                guard character.isASCII, !character.isWhitespace else { return nil }
                body.append(character)
            }
            lastWasWildcard = false
        }

        var suffix = ""
        if trailingSeparator {
            if endAnchor {
                suffix = separator + "?$"
            } else if prefix == domainAnchor && !rest.isEmpty && rest.allSatisfy(isHostCharacter) {
                // http(s) URLs always have "/" or ":port" after the host.
                suffix = "[/:]"
            } else {
                // A separator, or the end of the URL.
                suffix = "(" + separator + ".*)?$"
            }
        } else if endAnchor {
            suffix = "$"
        }

        let filter = prefix + body + suffix
        if filter.isEmpty || filter == "^" { return ".*" }
        return filter
    }

    static func isHostCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "." || character == "-")
    }

    /// `a.com|~b.com` (or comma-separated) as WebKit domains with a leading `*`. nil if a domain isn't plain.
    static func parseDomains(_ text: Substring, separator: Character) -> (positive: [String], negative: [String])? {
        var positive: [String] = []
        var negative: [String] = []
        for part in text.split(separator: separator) {
            let entry = part.trimmingCharacters(in: .whitespaces)
            if entry.isEmpty { continue }
            let negated = entry.hasPrefix("~")
            guard let domain = plainDomain(negated ? Substring(entry.dropFirst()) : Substring(entry)) else { return nil }
            let value = "*" + domain
            if negated {
                if !negative.contains(value) { negative.append(value) }
            } else if !positive.contains(value) {
                positive.append(value)
            }
        }
        return (positive, negative)
    }

    /// A lowercase ASCII host like `ads.example.com`; nil for wildcards like `google.*`, IPs with ports, etc.
    static func plainDomain(_ text: Substring) -> String? {
        let domain = text.lowercased()
        guard !domain.isEmpty, !domain.hasPrefix("."), !domain.hasSuffix("."), !domain.hasPrefix("-"), !domain.contains("..") else { return nil }
        guard domain.utf8.allSatisfy({ ($0 >= 0x61 && $0 <= 0x7A) || ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x2D }) else { return nil }
        return domain
    }
}

/// Turns converted lists into JSON strings WebKit can compile, one per WKContentRuleList.
public enum ContentBlockerJSON {
    /// Blocking rules in one WKContentRuleList, below WebKit's limit with the tail added.
    public static let maxBlockingRules = 40_000

    /// Each list holds up to `maxBlockingRules` blocking rules, then every exception, then the
    /// allowed-sites rule last (WebKit's ignore-previous-rules only applies inside one list, so
    /// exceptions and allowed sites are repeated in every list). Empty input gives no lists.
    public static func lists(from outputs: [FilterListConverter.Output], allowedSites: [String], maxBlockingRules: Int = ContentBlockerJSON.maxBlockingRules) -> [String] {
        var tail = outputs.flatMap { $0.exceptions }
        if let allow = allowRule(for: allowedSites) { tail.append(allow) }
        let encodedTail = encode(tail)
        return chunks(outputs.flatMap { $0.blocking }, size: maxBlockingRules).map { joined([encode($0), encodedTail]) }
    }

    /// `rules` cut, in order, into runs of at most `size` (at least 1). Empty input gives no runs.
    public static func chunks(_ rules: [ContentBlockerRule], size: Int = ContentBlockerJSON.maxBlockingRules) -> [[ContentBlockerRule]] {
        let size = max(1, size)
        return stride(from: 0, to: rules.count, by: size).map { Array(rules[$0..<min($0 + size, rules.count)]) }
    }

    /// Rule arrays from `encode`, as one array in the same order: a list's blocking rules are encoded
    /// once, and a change to the allowed sites re-encodes only the short tail.
    public static func joined(_ encoded: [String]) -> String {
        let bodies = encoded.map { $0.dropFirst().dropLast() }.filter { !$0.isEmpty }
        return "[" + bodies.joined(separator: ",") + "]"
    }

    /// `{"trigger":{"url-filter":".*","if-domain":["*site",...]},"action":{"type":"ignore-previous-rules"}}`, nil when no sites.
    public static func allowRule(for sites: [String]) -> ContentBlockerRule? {
        var domains: [String] = []
        for site in sites {
            guard let normalized = AdBlockSites.normalize(site) else { continue }
            let domain = "*" + normalized
            if !domains.contains(domain) { domains.append(domain) }
        }
        guard !domains.isEmpty else { return nil }
        return ContentBlockerRule(trigger: .init(urlFilter: ".*", ifDomain: domains), action: .ignorePreviousRules)
    }

    public static func encode(_ rules: [ContentBlockerRule]) -> String {
        JSONCoding.string(rules, or: "[]")
    }
}

/// Sites where the user turned blocking off. Stored by the feature as JSON.
public struct AdBlockSites: Codable, Hashable, Sendable {
    /// Sorted, unique, lowercase hosts without a leading "www.".
    public private(set) var allowed: [String]

    public init(allowed: [String] = []) {
        self.allowed = Array(Set(allowed.compactMap(Self.normalize))).sorted()
    }

    private enum CodingKeys: String, CodingKey {
        case allowed
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(allowed: try container.decodeIfPresent([String].self, forKey: .allowed) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(allowed, forKey: .allowed)
    }

    /// The site to show and store for a page: lowercase host without "www.". nil for non-http(s) or no host.
    public static func site(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", let host = url.host else { return nil }
        return site(host: host)
    }

    /// Also accepts a typed value like "https://www.Example.com/path" or "example.com"; nil if it isn't a host.
    public static func normalize(_ text: String) -> String? {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let schemeEnd = rest.range(of: "://") {
            let scheme = rest[..<schemeEnd.lowerBound]
            guard scheme == "http" || scheme == "https" else { return nil }
            rest = String(rest[schemeEnd.upperBound...])
        }
        if let end = rest.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            rest = String(rest[..<end])
        }
        if let at = rest.lastIndex(of: "@") {
            rest = String(rest[rest.index(after: at)...])
        }
        if let colon = rest.firstIndex(of: ":") {
            // Only a port may follow the host; "about:blank" and "mailto:x" are not hosts.
            let port = rest[rest.index(after: colon)...]
            guard !port.isEmpty, port.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            rest = String(rest[..<colon])
        }
        return site(host: rest)
    }

    /// True when the host or one of its parent domains is allowed.
    public func isAllowed(_ host: String) -> Bool {
        guard var candidate = Self.site(host: host) else { return false }
        while true {
            if allowed.contains(candidate) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    public mutating func setAllowed(_ site: String, _ isAllowed: Bool) {
        guard let site = Self.normalize(site) else { return }
        if isAllowed {
            guard !allowed.contains(site) else { return }
            allowed.append(site)
            allowed.sort()
        } else {
            allowed.removeAll { $0 == site }
        }
    }

    static func site(host: String) -> String? {
        var host = host.lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        host = HostName.withoutWWW(host)
        return FilterListConverter.plainDomain(Substring(host))
    }
}
