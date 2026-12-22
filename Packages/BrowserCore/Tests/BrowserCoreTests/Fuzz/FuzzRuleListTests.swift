@testable import AdBlockRules
@testable import BrowserCore
import Foundation
import Testing

extension FuzzTests {
    /// Rule lists Koru compiles: filter lists from the internet and the cookie banner rules.
    @Suite struct FuzzRuleListTests {
        static let options = [
            "third-party", "~third-party", "3p", "1p", "script", "~script", "image", "css", "xhr", "frame", "~frame", "document",
            "match-case", "important", "domain=example.com", "domain=~a.com|b.co.uk", "domain=", "domain=*.x", "domain=A.COM",
            "popup", "redirect=noop.js", "~important", "websocket", "object-subrequest",
        ]
        static let selectors = [
            ".ad", "#banner", "div[class=\"a\"]", "a:has(b)", "p > q", "[x='y\\']", "x{y}", "(", "+js(x)", "div:nth-child(2)", "^script", "", ".a, .b",
        ]

        static func filterLine(_ gen: inout FuzzGen) -> String {
            switch gen.below(10) {
            case 0:
                return gen.text(parts: 1...3)
            case 1:
                // Only anchors and wildcards: a pattern for every address.
                var pattern = gen.chance(50) ? "@@" : ""
                for _ in 0..<gen.int(1...4) { pattern += gen.pick(["*", "^", "|", "||"]) }
                return pattern + (gen.chance(30) ? "$" + gen.pick(["important", "match-case", "domain="]) : "")
            case 2, 3, 4:
                var domains: [String] = []
                for _ in 0..<gen.int(0...3) { domains.append(gen.pick(["example.com", "~a.com", "b.co.uk", "*.x", "A.COM", "", "x\u{202E}.com"])) }
                let marker = gen.pick(FilterListConverter.cosmeticMarkers)
                return domains.joined(separator: ",") + marker + gen.pick(Self.selectors) + (gen.chance(30) ? gen.word() : "")
            default:
                var line = gen.pick(["", "@@", "||", "|", "@@||", "@@|", "/"])
                for _ in 0..<gen.int(1...5) { line += gen.pick(["*", "^", "/", ".", "ads", "?", "$$", "|", "(", "\\", "{2}", "#", "-", gen.word()]) }
                if gen.chance(60) {
                    var chosen: [String] = []
                    for _ in 0..<gen.int(1...3) { chosen.append(gen.pick(Self.options)) }
                    line += "$" + chosen.joined(separator: ",")
                }
                return line
            }
        }

        /// A network line whose pattern is only anchors and wildcards, with no option that narrows it.
        static func matchesEverything(_ line: Substring) -> Bool {
            let body = line.trimmingCharacters(in: .whitespaces)
            let rest = body.hasPrefix("@@") ? body.dropFirst(2) : Substring(body)
            let dollar = rest.lastIndex(of: "$")
            let pattern = dollar.map { rest[..<$0] } ?? rest
            let options = dollar.map { rest[rest.index(after: $0)...].split(separator: ",").map(String.init) } ?? []
            return !body.contains("#") && pattern.allSatisfy { "*^|".contains($0) }
                && options.allSatisfy { ["important", "match-case", "domain="].contains($0) }
        }

        @Test func filterListsBecomeRulesWebKitTakes() {
            Fuzz.run("FilterListConverter", corpus: ["@@^", "^", "||^", "*^*", "@@|", "@@*^|", "|*", "@@||^$important"], generate: { gen -> String in
                var lines: [String] = []
                for _ in 0..<gen.int(1...20) { lines.append(Self.filterLine(&gen)) }
                return lines.joined(separator: gen.pick(["\n", "\r\n", "\r"]))
            }, check: { text, check in
                let output = FilterListConverter.convert(text)
                let rules = output.blocking + output.exceptions
                for rule in rules {
                    let trigger = rule.trigger
                    check.require(!trigger.urlFilter.isEmpty && trigger.urlFilter.utf8.allSatisfy { $0 < 0x80 }, "url-filter \(trigger.urlFilter.debugDescription)")
                    check.require((try? NSRegularExpression(pattern: trigger.urlFilter)) != nil, "url-filter \(trigger.urlFilter.debugDescription) doesn't compile")
                    for domain in (trigger.ifDomain ?? []) + (trigger.unlessDomain ?? []) {
                        let name = String(domain.dropFirst())
                        check.require(domain.hasPrefix("*") && FilterListConverter.plainDomain(Substring(name)) == name, "domain \(domain.debugDescription)")
                    }
                    switch rule.action.type {
                    case "css-display-none":
                        let selector = rule.action.selector ?? ""
                        check.require(!selector.isEmpty && !selector.contains("{") && !selector.contains("}"), "selector \(selector.debugDescription)")
                    case "block", "ignore-previous-rules":
                        let everywhere = trigger.ifDomain == nil && trigger.unlessDomain == nil && trigger.loadType == nil && trigger.resourceType == nil
                        check.require(!(everywhere && trigger.urlFilter == ".*"), "a \(rule.action.type) rule for every request everywhere")
                    default:
                        check.require(false, "action \(rule.action.type)")
                    }
                }
                for line in text.split(whereSeparator: \.isNewline) where Self.matchesEverything(line) {
                    let single = FilterListConverter.convert(String(line))
                    check.require(single.blocking.isEmpty && single.exceptions.isEmpty, "\(line.debugDescription) matches every address")
                }
                let lists = ContentBlockerJSON.lists(from: [output], allowedSites: ["example.com", text], maxBlockingRules: 7)
                for list in lists {
                    let parsed = try? JSONSerialization.jsonObject(with: Data(list.utf8)) as? [Any]
                    check.require(parsed?.isEmpty == false, "a list that isn't JSON")
                }
            })
        }

        static func cookieBannerRules(_ gen: inout FuzzGen) -> Data {
            let edges = ["0", "1", "2", "-1", "-5", "9223372036854775807", "1.5", "\"1\"", "null"]
            var strings: [String] = []
            for _ in 0..<gen.int(0...4) { strings.append(FuzzGen.quoted(gen.text(parts: 0...2))) }
            var rules: [String] = []
            for _ in 0..<gen.int(0...3) {
                let step = #"{"e":\#(gen.pick(edges)),"then":[{"c":\#(gen.pick(edges))}],"if":{"v":\#(gen.pick(edges))},"any":[[]]}"#
                let steps = gen.chance(80) ? "[" + step + "]" : gen.jsonScalar()
                let pattern = gen.chance(70) ? FuzzGen.quoted(gen.pick([".*", "(", "^https://example\\.com", "", "a{1,99999}", "(a+)+$"])) : gen.jsonScalar()
                let prehide = "[" + gen.pick(edges) + "," + gen.pick(edges) + "]"
                var fields = [FuzzGen.quoted(gen.word()), gen.jsonScalar(), gen.jsonScalar(), pattern, gen.pick(["1", "10", "12", "20", "22", "0", "\"x\""]), prehide, steps, steps, steps, steps]
                if gen.chance(10) { fields.removeLast(gen.int(1...3)) }
                rules.append("[" + fields.joined(separator: ",") + "]")
            }
            var ranges: [String] = []
            for _ in 0..<3 { ranges.append("[" + gen.pick(edges + [String(rules.count)]) + "," + gen.pick(edges + [String(rules.count)]) + "]") }
            let index = gen.chance(90)
                ? #"{"genericRuleRange":\#(ranges[0]),"frameRuleRange":\#(ranges[1]),"specificRuleRange":\#(ranges[2]),"genericStringEnd":\#(gen.pick(edges)),"frameStringEnd":\#(gen.pick(edges))}"#
                : gen.jsonScalar()
            let text = #"{"v":\#(gen.jsonScalar()),"s":[\#(strings.joined(separator: ","))],"r":[\#(rules.joined(separator: ","))],"index":\#(index)}"#
            return Data((gen.chance(20) ? gen.mutate(text) : text).utf8)
        }

        @Test func cookieBannerRulesNeverIndexPastTheirEnd() {
            let corpus = [
                #"{"v":1,"s":["a"],"r":[],"index":{"genericRuleRange":[-1,0],"frameRuleRange":[0,0],"specificRuleRange":[0,0],"genericStringEnd":0,"frameStringEnd":0}}"#,
                #"{"v":1,"s":["a"],"r":[],"index":{"genericRuleRange":[0,0],"frameRuleRange":[0,0],"specificRuleRange":[0,0],"genericStringEnd":-1,"frameStringEnd":-1}}"#,
                #"{"v":1,"s":[],"r":[],"index":7}"#,
                #"{"v":1,"s":["a"],"r":[["n",0,0,"",0,[9223372036854775807],[],[],[],[]]],"index":{"genericRuleRange":[0,1],"frameRuleRange":[0,1],"specificRuleRange":[0,1],"genericStringEnd":1,"frameStringEnd":1}}"#,
            ].map { Data($0.utf8) }
            Fuzz.run("CookieBannerRules", corpus: corpus, generate: Self.cookieBannerRules) { data, check in
                guard let rules = try? CookieBannerRules(data: data) else { return }
                for url in ["https://example.com/", "", "\u{202E}"] {
                    for mainFrame in [true, false] {
                        let json = rules.json(url: url, mainFrame: mainFrame)
                        let parsed = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                        check.require(parsed?["s"] is [Any] && parsed?["r"] is [Any], "ruleset isn't JSON: \(json.prefix(200))")
                    }
                }
            }
        }
    }
}
