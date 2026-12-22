@testable import AdBlockRules
@testable import BrowserCore
import Foundation
import Testing

@Suite struct FilterListConverterTests {
    typealias Rule = ContentBlockerRule
    let anchor = #"^[^:]+://+([^:/]+\.)?"#

    func rules(_ text: String) -> [Rule] { FilterListConverter.convert(text).blocking }
    func filters(_ text: String) -> [String] { rules(text).map(\.trigger.urlFilter) }

    @Test func ignoresCommentsHeadersAndBlankLines() {
        let output = FilterListConverter.convert("[Adblock Plus 2.0]\n! Title: EasyList\r\n\n   \n# hosts comment\n")
        #expect(output == FilterListConverter.Output())
    }

    @Test func domainAnchorBecomesSchemeAndSubdomains() {
        let rule = rules("||ads.example.com^").first
        #expect(rule == Rule(trigger: .init(urlFilter: anchor + #"ads\.example\.com[/:]"#), action: .block))
        #expect(filters("||ads.example.com/banner^") == [anchor + #"ads\.example\.com/banner([/:?=&].*)?$"#])
        #expect(filters("||a.com^*.js") == [anchor + #"a\.com[/:?=&].*\.js"#])
    }

    @Test func anchorsWildcardsAndEscapes() {
        #expect(filters("|https://x.com/ad*.js|") == [#"^https://x\.com/ad.*\.js$"#])
        #expect(filters("*ads**banner*") == ["ads.*banner"])
        #expect(filters("-ad-300x250.") == [#"-ad-300x250\."#])
        #expect(filters("/ad(1)+[x]?{y}") == [#"/ad\(1\)\+\[x\]\?\{y\}"#])
        #expect(filters("/banner/*/img^") == [#"/banner/.*/img([/:?=&].*)?$"#])
    }

    @Test func typeAndPartyOptions() {
        let rule = rules("||t.com^$third-party,script,image,stylesheet").first
        #expect(rule?.trigger.loadType == ["third-party"])
        #expect(rule?.trigger.resourceType == ["script", "image", "style-sheet"])
        let xhr = rules("/track.$xmlhttprequest,~third-party,object,font,media,websocket,ping,other").first
        #expect(xhr?.trigger.loadType == ["first-party"])
        #expect(xhr?.trigger.resourceType == ["font", "media", "raw", "websocket", "ping", "other"])
    }

    @Test func subdocumentIsAChildFrameDocument() {
        let frame = rules("||f.com^$subdocument")
        #expect(frame.map(\.trigger.resourceType) == [["document"]])
        #expect(frame.first?.trigger.loadContext == ["child-frame"])
        // Mixed with other types it needs a second rule, so scripts aren't limited to frames.
        let mixed = rules("||f.com^$script,subdocument")
        #expect(mixed.map(\.trigger.resourceType) == [["script"], ["document"]])
        #expect(mixed.map(\.trigger.loadContext) == [nil, ["child-frame"]])
    }

    @Test func negatedTypesMeanAllOthers() {
        let negated = rules("/ad.$~script,~image")
        #expect(negated.map(\.trigger.resourceType) == [
            ["style-sheet", "font", "media", "raw", "websocket", "ping", "other"], ["document"],
        ])
        #expect(rules("/ad.$script,~script").isEmpty)
    }

    @Test func domainOptions() {
        let both = rules("/ad.$domain=A.com|~b.com").first?.trigger
        #expect(both?.ifDomain == ["*a.com"])
        #expect(both?.unlessDomain == nil)
        let negative = rules("/ad.$domain=~b.com|~c.org").first?.trigger
        #expect(negative?.ifDomain == nil)
        #expect(negative?.unlessDomain == ["*b.com", "*c.org"])
    }

    @Test func matchCaseAndImportant() {
        let rule = rules("/Ad.$match-case,important").first
        #expect(rule?.trigger.urlFilter == #"/Ad\."#)
        #expect(rule?.trigger.urlFilterIsCaseSensitive == true)
    }

    @Test func skipsWhatWebKitCantExpress() {
        let lines = [
            "/ad.$csp=script-src 'self'", "||a.com^$redirect=noop.js", "/ad.$popup", "||a.com^$removeparam=x",
            "||a.com^$document", "/banner[0-9]+/", "||пример.рф^", "/ad.$domain=google.*",
            "@@||a.com^$elemhide", "@@||a.com^$generichide", "@@", "/ad.$badfilter",
        ]
        let output = FilterListConverter.convert(lines.joined(separator: "\n"))
        #expect(output.blocking.isEmpty)
        #expect(output.exceptions.isEmpty)
        #expect(output.skipped == lines.count)
    }

    @Test func exceptionsIgnorePreviousRules() {
        let output = FilterListConverter.convert("||ads.com^\n@@||good.com/ads.js$script")
        #expect(output.blocking.count == 1)
        #expect(output.exceptions == [
            Rule(trigger: .init(urlFilter: anchor + #"good\.com/ads\.js"#, resourceType: ["script"]), action: .ignorePreviousRules),
        ])
    }

    @Test func documentExceptionAllowsTheWholeSite() {
        let expected = Rule(trigger: .init(urlFilter: ".*", ifDomain: ["*good.com"]), action: .ignorePreviousRules)
        #expect(FilterListConverter.convert("@@||good.com^$document").exceptions == [expected])
        #expect(FilterListConverter.convert("@@||good.com^$document,domain=x.com").exceptions == [expected])
        #expect(FilterListConverter.convert("@@||good.com/path$document").skipped == 1)
    }

    @Test func genericHidingIsBatched() {
        let output = FilterListConverter.convert("##.ad\n##.banner\n##.ad")
        #expect(output.blocking == [Rule(trigger: .init(urlFilter: ".*"), action: .hide(".ad, .banner"))])

        let many = (0..<600).map { "##.ad-\($0)" }.joined(separator: "\n")
        let batches = rules(many)
        #expect(batches.count == 3)
        #expect(batches.map { $0.action.selector?.components(separatedBy: ", ").count } == [250, 250, 100])
        #expect(batches.first?.action.selector?.hasPrefix(".ad-0, .ad-1, ") == true)
    }

    @Test func domainHiding() {
        let triggers = rules("A.com,b.com##.x\n~a.com##.y\na.com,~b.a.com##.z").map(\.trigger)
        #expect(triggers.map(\.ifDomain) == [["*a.com", "*b.com"], nil, ["*a.com"]])
        #expect(triggers.map(\.unlessDomain) == [nil, ["*a.com"], nil])
        #expect(rules("a.com##.x\na.com##.w").map(\.action.selector) == [".x, .w"])
    }

    @Test func hidingExceptionsNarrowGenericRules() {
        let output = FilterListConverter.convert("example.com#@#.ad\n##.ad\n##.other\nother.com#@#.ad\n#@#.gone\n##.gone\nx.com#@#.missing")
        #expect(output.skipped == 0)
        #expect(output.exceptions.isEmpty)
        #expect(output.blocking == [
            Rule(trigger: .init(urlFilter: ".*", unlessDomain: ["*example.com", "*other.com"]), action: .hide(".ad")),
            Rule(trigger: .init(urlFilter: ".*"), action: .hide(".other")),
        ])
    }

    @Test func skipsExtendedCosmeticSyntax() {
        let lines = [
            "#?#div:-abp-has(.x)", "example.com#$#body { color: red }", "example.com#%#window.x=1", "##+js(nobab)",
            "##^script", "##div:has-text(Ad)", "##.a:has(.b)", "##div:is(.a)", "##[-ext-has=\".x\"]", "##.broken[",
            "google.*##.ad",
        ]
        let output = FilterListConverter.convert(lines.joined(separator: "\n"))
        #expect(output.blocking.isEmpty)
        #expect(output.skipped == lines.count)
        #expect(rules("example.com##div:not(.a) > a[href^=\"http://ads\"]").count == 1)
    }

    @Test func genericHidingKeepsOnlySelectorsKeyedByClassOrID() {
        let keyed = [".ad", "#banner", "div.ad", ".top > .ad-slot", "aside .sponsor", ".a, #b", "div[data-x] .ad", ".ad:not([hidden])"]
        let unkeyed = ["a[href*=\"ads.\"]", "[id^=\"div-gpt\"]", "div > span", ".ad > a", "div:not(.a)", ".a, div", "#x a[href]"]
        for selector in keyed { #expect(FilterListConverter.isKeyedSelector(selector), "\(selector)") }
        for selector in unkeyed { #expect(!FilterListConverter.isKeyedSelector(selector), "\(selector)") }

        let output = FilterListConverter.convert("##.ad\n##a[href*=\"ads.\"]\nexample.com##a[href*=\"ads.\"]\n~example.com##[id^=\"gpt\"]")
        #expect(output.skipped == 0)
        #expect(output.blocking.map(\.action.selector) == [".ad", "a[href*=\"ads.\"]"])
        #expect(output.blocking.last?.trigger.ifDomain == ["*example.com"])
    }

    @Test func outputIsDeterministic() {
        let text = "##.b\n||a.com^\n##.a\nx.com##.c\n||b.com^$script"
        let first = FilterListConverter.convert(text)
        #expect(first == FilterListConverter.convert(text))
        #expect(first.blocking.map(\.action.type) == ["block", "block", "css-display-none", "css-display-none"])
    }
}

@Suite struct ContentBlockerJSONTests {
    typealias Rule = ContentBlockerRule

    @Test func encodesWebKitKeys() throws {
        let rule = Rule(
            trigger: .init(
                urlFilter: #"^https://a\.com/"#, urlFilterIsCaseSensitive: true, ifDomain: ["*a.com"], unlessDomain: ["*b.com"],
                resourceType: ["document"], loadType: ["third-party"], loadContext: ["child-frame"]
            ),
            action: .hide(".ad")
        )
        let json = ContentBlockerJSON.encode([rule])
        for key in ["url-filter", "url-filter-is-case-sensitive", "if-domain", "unless-domain", "resource-type", "load-type", "load-context", "selector"] {
            #expect(json.contains("\"\(key)\""))
        }
        #expect(!json.contains(#"\/"#))
        #expect(try JSONDecoder().decode([Rule].self, from: Data(json.utf8)) == [rule])

        let block = ContentBlockerJSON.encode([Rule(trigger: .init(urlFilter: "ads"), action: .block)])
        #expect(block == #"[{"action":{"type":"block"},"trigger":{"url-filter":"ads"}}]"#)
    }

    @Test func allowRuleCoversSites() {
        #expect(ContentBlockerJSON.allowRule(for: []) == nil)
        #expect(ContentBlockerJSON.allowRule(for: ["about:blank"]) == nil)
        let rule = ContentBlockerJSON.allowRule(for: ["a.com", "www.B.com", "a.com"])
        #expect(rule == Rule(trigger: .init(urlFilter: ".*", ifDomain: ["*a.com", "*b.com"]), action: .ignorePreviousRules))
        #expect(ContentBlockerJSON.encode([rule!]) == #"[{"action":{"type":"ignore-previous-rules"},"trigger":{"if-domain":["*a.com","*b.com"],"url-filter":".*"}}]"#)
    }

    @Test func listsRepeatExceptionsAndAllowRuleInEveryChunk() throws {
        let block = (0..<3).map { Rule(trigger: .init(urlFilter: "ad\($0)"), action: .block) }
        let more = (3..<5).map { Rule(trigger: .init(urlFilter: "ad\($0)"), action: .block) }
        let exception = Rule(trigger: .init(urlFilter: "good"), action: .ignorePreviousRules)
        let outputs = [
            FilterListConverter.Output(blocking: block, exceptions: [exception]),
            FilterListConverter.Output(blocking: more),
        ]
        let lists = ContentBlockerJSON.lists(from: outputs, allowedSites: ["a.com"], maxBlockingRules: 2)
        let decoded = try lists.map { try JSONDecoder().decode([Rule].self, from: Data($0.utf8)) }
        let allow = ContentBlockerJSON.allowRule(for: ["a.com"])
        #expect(decoded.map(\.count) == [4, 4, 3])
        #expect(decoded.flatMap { $0.dropLast(2) } == block + more)
        for list in decoded {
            #expect(list.last == allow)
            #expect(list[list.count - 2] == exception)
        }

        let noSites = ContentBlockerJSON.lists(from: outputs, allowedSites: [])
        #expect(noSites.count == 1)
        #expect(try JSONDecoder().decode([Rule].self, from: Data(noSites[0].utf8)).last == exception)
    }

    @Test func chunksKeepOrderAndSize() {
        let rules = (0..<5).map { Rule(trigger: .init(urlFilter: "ad\($0)"), action: .block) }
        let chunks = ContentBlockerJSON.chunks(rules, size: 2)
        #expect(chunks.map(\.count) == [2, 2, 1])
        #expect(chunks.flatMap { $0 } == rules)
        #expect(ContentBlockerJSON.chunks([], size: 2).isEmpty)
        #expect(ContentBlockerJSON.chunks(rules, size: 0).count == 5)
    }

    @Test func joinedEncodingEqualsEncodingTheWhole() {
        let block = (0..<3).map { Rule(trigger: .init(urlFilter: "ad\($0)"), action: .block) }
        let tail = [Rule(trigger: .init(urlFilter: "good"), action: .ignorePreviousRules)]
        let joined = ContentBlockerJSON.joined([ContentBlockerJSON.encode(block), ContentBlockerJSON.encode(tail)])
        #expect(joined == ContentBlockerJSON.encode(block + tail))
        #expect(ContentBlockerJSON.joined([ContentBlockerJSON.encode(block), "[]"]) == ContentBlockerJSON.encode(block))
        #expect(ContentBlockerJSON.joined(["[]", "[]"]) == "[]")
    }

    @Test func preparedListsCutEncodeAndGatherOnce() throws {
        let block = (0..<5).map { Rule(trigger: .init(urlFilter: "ad\($0)"), action: .block) }
        let first = Rule(trigger: .init(urlFilter: "good1"), action: .ignorePreviousRules)
        let second = Rule(trigger: .init(urlFilter: "good2"), action: .ignorePreviousRules)
        let outputs = [
            FilterListConverter.Output(blocking: Array(block[..<3]), exceptions: [first]),
            FilterListConverter.Output(blocking: Array(block[3...]), exceptions: [second]),
        ]
        let prepared = PreparedRuleLists(outputs, size: 2)
        #expect(prepared.ruleCount == 5)
        #expect(prepared.chunks == [Array(block[0..<2]), Array(block[2..<4]), [block[4]]])
        #expect(prepared.encodedChunks == prepared.chunks.map { ContentBlockerJSON.encode($0) })
        #expect(prepared.exceptions == [first, second])
        let lists = prepared.lists(tail: prepared.exceptions)
        #expect(lists.count == 3)
        #expect(try JSONDecoder().decode([Rule].self, from: Data(lists[2].utf8)) == [block[4], first, second])
        #expect(lists == ContentBlockerJSON.lists(from: outputs, allowedSites: [], maxBlockingRules: 2))
        #expect(PreparedRuleLists([]).encodedChunks.isEmpty)
    }

    @Test func emptyInputGivesNoLists() {
        #expect(ContentBlockerJSON.lists(from: [], allowedSites: ["a.com"]).isEmpty)
        #expect(ContentBlockerJSON.lists(from: [FilterListConverter.Output(skipped: 3)], allowedSites: []).isEmpty)
    }
}

@Suite struct AdBlockSitesTests {
    @Test func siteForURL() {
        #expect(AdBlockSites.site(for: URL(string: "https://www.Example.com/path?q=1")!) == "example.com")
        #expect(AdBlockSites.site(for: URL(string: "http://news.example.com:8080/")!) == "news.example.com")
        #expect(AdBlockSites.site(for: URL(string: "about:blank")!) == nil)
        #expect(AdBlockSites.site(for: URL(string: "file:///x")!) == nil)
    }

    @Test func normalizesTypedValues() {
        #expect(AdBlockSites.normalize("https://www.Example.com/path") == "example.com")
        #expect(AdBlockSites.normalize("  example.com ") == "example.com")
        #expect(AdBlockSites.normalize("Sub.Example.com:8080/x") == "sub.example.com")
        #expect(AdBlockSites.normalize("www.example.com") == "example.com")
        for bad in ["", "not a host", "about:blank", "file:///x", "ftp://example.com", "exa_mple.com", ".com"] {
            #expect(AdBlockSites.normalize(bad) == nil, "\(bad)")
        }
    }

    @Test func allowedIsSortedUniqueAndCoversSubdomains() {
        var sites = AdBlockSites(allowed: ["www.b.com", "A.com", "b.com", "not a host"])
        #expect(sites.allowed == ["a.com", "b.com"])
        sites.setAllowed("https://news.c.org/x", true)
        sites.setAllowed("a.com", true)
        sites.setAllowed("about:blank", true)
        #expect(sites.allowed == ["a.com", "b.com", "news.c.org"])

        #expect(sites.isAllowed("a.com"))
        #expect(sites.isAllowed("WWW.a.com"))
        #expect(sites.isAllowed("ads.cdn.a.com"))
        #expect(!sites.isAllowed("nota.com"))
        #expect(!sites.isAllowed("c.org"))
        #expect(sites.isAllowed("x.news.c.org"))

        sites.setAllowed("www.a.com", false)
        #expect(sites.allowed == ["b.com", "news.c.org"])
        #expect(!sites.isAllowed("a.com"))
    }

    @Test func codableNormalizes() throws {
        let decoded = try JSONDecoder().decode(AdBlockSites.self, from: Data(#"{"allowed":["www.Z.com","a.com","a.com"]}"#.utf8))
        #expect(decoded.allowed == ["a.com", "z.com"])
        let data = try JSONEncoder().encode(decoded)
        #expect(try JSONDecoder().decode(AdBlockSites.self, from: data) == decoded)
    }
}
