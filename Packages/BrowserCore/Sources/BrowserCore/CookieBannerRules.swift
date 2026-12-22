import Foundation

/// DuckDuckGo Autoconsent's rules (`autoconsent-rules.json`, its "compact" format), and the subset
/// one frame needs. Every frame asks for its rules when it starts, so no page parses the rules of
/// every site: a main frame gets the generic rules plus those for its address, other frames only
/// the few that run in frames. Same choice as Autoconsent's own `filterCompactRules`, which this
/// follows step by step, but each rule and string is encoded once, up front.
///
/// A rule whose address pattern doesn't compile here is sent anyway: Autoconsent checks the pattern
/// again before using a rule, so sending one too many costs bytes, never a wrong click.
///
/// One change to the rules themselves: generic rules don't prehide with `:has()` selectors.
/// Autoconsent hides every rule's prehide selectors with one stylesheet until it's done, and in
/// WebKit 160-odd `:has()` selectors make every DOM change and the page's first layout slower
/// (CI: about 330 ms a new tab, +25% DOM work). Site rules keep theirs, and generic banners are
/// still found and rejected, only no longer hidden before that.
public struct CookieBannerRules: Sendable {
    struct Rule: Sendable {
        /// The rule as JSON, exactly as it came.
        var json: String
        var pattern: Matcher?
        /// `runContext.main` and `.frame` packed: 1 frames only; 10, 12, 20, 22 main frame only.
        var runContext: Int
        /// The strings (selectors) its steps and prehide list use, by index.
        var strings: [Int]
    }

    /// The address pattern of a rule. `NSRegularExpression` is immutable and safe to share across threads.
    final class Matcher: @unchecked Sendable {
        let regex: NSRegularExpression?
        init(_ pattern: String) { regex = try? NSRegularExpression(pattern: pattern) }

        func matches(_ url: String) -> Bool {
            guard let regex else { return true }
            return regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil
        }
    }

    struct Index: Decodable, Sendable {
        var genericRuleRange: [Int]
        var frameRuleRange: [Int]
        var specificRuleRange: [Int]
        var genericStringEnd: Int
        var frameStringEnd: Int
    }

    public enum Failure: Error { case malformed(String) }

    private let version: String
    /// Each string, as JSON.
    private let strings: [String]
    private let rules: [Rule]
    private let index: Index
    /// What a main frame with no site rule gets, which is most of them.
    private let genericOnly: String

    /// The step keys whose value is a string's index (`exists`, `visible`, `waitForThenClick`,
    /// `click`, `waitFor`, `waitForVisible`, `hide`, `cookieContains`).
    private static let stringKeys = ["e", "v", "c", "k", "w", "wv", "h", "cc"]

    public init(data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = root["v"], let strings = root["s"] as? [String], let rules = root["r"] as? [[Any]],
              let indexObject = root["index"] as? [String: Any] else { throw Failure.malformed("v, s, r and index") }
        index = try JSONDecoder().decode(Index.self, from: JSONSerialization.data(withJSONObject: indexObject))
        guard [index.genericRuleRange, index.frameRuleRange, index.specificRuleRange].allSatisfy({ $0.count == 2 && $0[0] >= 0 && $0[0] <= $0[1] && $0[1] <= rules.count }),
              (0...strings.count).contains(index.frameStringEnd), (0...strings.count).contains(index.genericStringEnd) else { throw Failure.malformed("index") }
        self.version = try Self.fragment(version)
        self.strings = try strings.map(Self.fragment)
        let generic = Self.range(index.genericRuleRange)
        self.rules = try rules.enumerated().map { position, original in
            var rule = original
            guard rule.count >= 10, let runContext = rule[4] as? Int, var prehide = rule[5] as? [Int] else { throw Failure.malformed("rule") }
            if generic.contains(position) {
                prehide = prehide.filter { !(strings.indices.contains($0) && strings[$0].contains(":has(")) }
                rule[5] = prehide
            }
            let pattern = (rule[3] as? String).flatMap { $0.isEmpty ? nil : Matcher($0) }
            var used = Set(prehide)
            for steps in rule[6...9] { Self.collectStrings(steps, into: &used) }
            return Rule(json: try Self.fragment(rule), pattern: pattern, runContext: runContext, strings: used.sorted())
        }
        genericOnly = Self.ruleset(
            version: self.version,
            strings: self.strings[..<index.genericStringEnd].joined(separator: ","),
            rules: self.rules[Self.range(index.genericRuleRange)].map(\.json)
        )
    }

    /// The ruleset for one frame, as JSON for Autoconsent's `initialize`.
    public func json(url: String, mainFrame: Bool) -> String {
        if !mainFrame {
            let picked = rules[Self.range(index.frameRuleRange)].filter { runs($0, url: url, mainFrame: false) }
            return ruleset(picked, stringLimit: index.frameStringEnd)
        }
        let specific = rules[Self.range(index.specificRuleRange)].filter { runs($0, url: url, mainFrame: true) }
        if specific.isEmpty { return genericOnly }
        return ruleset(Array(rules[Self.range(index.genericRuleRange)]) + specific, stringLimit: strings.count)
    }

    private func runs(_ rule: Rule, url: String, mainFrame: Bool) -> Bool {
        if mainFrame && rule.runContext == 1 { return false }
        if !mainFrame && [20, 22, 10, 12].contains(rule.runContext) { return false }
        return rule.pattern?.matches(url) ?? true
    }

    /// The rules with only the strings they use; the others are sent empty, so indexes still line up.
    private func ruleset(_ picked: [Rule], stringLimit: Int) -> String {
        var used = Set<Int>()
        for rule in picked { used.formUnion(rule.strings) }
        // Indexes come from the file: one past the end (or Int.max) must not run past `strings`.
        let count = max(0, min(used.max() ?? -1, stringLimit - 1) + 1)
        let list = (0..<count).map { used.contains($0) ? strings[$0] : #""""# }
        return Self.ruleset(version: version, strings: list.joined(separator: ","), rules: picked.map(\.json))
    }

    private static func ruleset(version: String, strings: String, rules: [String]) -> String {
        #"{"v":"# + version + #","s":["# + strings + #"],"r":["# + rules.joined(separator: ",") + "]}"
    }

    private static func range(_ bounds: [Int]) -> Range<Int> { bounds[0]..<bounds[1] }

    private static func collectStrings(_ steps: Any, into used: inout Set<Int>) {
        guard let steps = steps as? [[String: Any]] else { return }
        for step in steps {
            for key in stringKeys { if let id = step[key] as? Int { used.insert(id) } }
            if let condition = step["if"] { collectStrings([condition], into: &used) }
            for key in ["then", "else", "any"] { if let nested = step[key] { collectStrings(nested, into: &used) } }
        }
    }

    private static func fragment(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}
