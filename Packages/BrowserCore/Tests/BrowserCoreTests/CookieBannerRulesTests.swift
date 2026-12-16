import Foundation
import Testing
@testable import BrowserCore

/// Checked against Autoconsent's own `filterCompactRules` (19.1.0) on the bundled rules, with the
/// generic rules' `:has()` prehide selectors removed first, as CookieBannerRules does.
@Suite struct CookieBannerRulesTests {
    struct Ruleset: Decodable {
        var v: Int
        var s: [String]
        var r: [[JSONValue]]

        var names: [String] { r.compactMap { if case .string(let name) = $0[1] { name } else { nil } } }
        var nonEmptyStrings: Int { s.filter { !$0.isEmpty }.count }
    }

    static let bundled = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("BrowserKit/Sources/CookieBanners/Resources/autoconsent-rules.json")

    static let rules = Result { try CookieBannerRules(data: Data(contentsOf: bundled)) }

    private func ruleset(_ url: String, mainFrame: Bool) throws -> Ruleset {
        try JSONDecoder().decode(Ruleset.self, from: Data(try Self.rules.get().json(url: url, mainFrame: mainFrame).utf8))
    }

    @Test func aMainFrameWithoutSiteRulesGetsTheGenericOnes() throws {
        let set = try ruleset("https://example.com/", mainFrame: true)
        #expect(set.r.count == 979)
        #expect(set.s.count == 4548)
        #expect(set.nonEmptyStrings == 4548)
    }

    @Test func aMainFrameAlsoGetsTheRulesForItsSite() throws {
        let news = try ruleset("https://www.zr.ru/news", mainFrame: true)
        #expect(news.r.count == 980)
        #expect(news.names.last == "zr.ru")
        #expect(news.s.count == 8234)
        #expect(news.nonEmptyStrings == 4418)

        let shop = try ruleset("https://www.zoomalia.fr/", mainFrame: true)
        #expect(shop.names.last == "zoomalia")
        #expect(shop.s.count == 8229)
        #expect(shop.nonEmptyStrings == 4420)
    }

    @Test func aFrameGetsOnlyTheFrameRulesAndTheirStrings() throws {
        for url in ["https://example.com/", "https://consent.cookiebot.com/x"] {
            let frame = try ruleset(url, mainFrame: false)
            #expect(frame.names == ["consentmanager-ncmp"])
            #expect(frame.s.count == 4548)
            #expect(frame.nonEmptyStrings == 3)
        }
    }

    @Test func genericRulesDontPrehideWithHas() throws {
        let set = try ruleset("https://example.com/", mainFrame: true)
        let prehide = set.r.flatMap { rule -> [String] in
            guard case .array(let ids) = rule[5] else { return [] }
            return ids.compactMap { if case .number(let id) = $0 { set.s[Int(id)] } else { nil } }
        }
        #expect(prehide.count == 823)
        #expect(!prehide.contains { $0.contains(":has(") })
    }

    @Test func aFrameIsAFractionOfTheFullRules() throws {
        let full = try Data(contentsOf: Self.bundled).count
        let frame = try Self.rules.get().json(url: "https://example.com/", mainFrame: false).utf8.count
        #expect(frame * 20 < full)
    }

    @Test func malformedRulesAreRefused() {
        #expect(throws: (any Error).self) { try CookieBannerRules(data: Data("{}".utf8)) }
        #expect(throws: (any Error).self) { try CookieBannerRules(data: Data(#"{"v":1,"s":[],"r":[],"index":{"genericRuleRange":[0,5],"frameRuleRange":[0,0],"specificRuleRange":[0,0],"genericStringEnd":0,"frameStringEnd":0}}"#.utf8)) }
    }
}
