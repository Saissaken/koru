import Foundation
import Testing
@testable import BrowserCore

@Suite struct HiddenElementsTests {
    @Test func hidesPerSiteInOrderWithoutDuplicates() throws {
        var hidden = HiddenElements()
        let added = [
            try hidden.hide(" #cookie-wall ", on: "example.com"),
            try hidden.hide("div.newsletter", on: "example.com"),
            try hidden.hide("#cookie-wall", on: "example.com"),
            try hidden.hide("#cookie-wall", on: "news.example"),
        ]
        #expect(added == [true, true, false, true])
        #expect(hidden.selectors(for: "example.com") == ["#cookie-wall", "div.newsletter"])
        #expect(hidden.selectors(for: "other.org").isEmpty)
        #expect(hidden.selectors(for: nil).isEmpty)
    }

    @Test func unhideAllForgetsOnlyThatSite() throws {
        var hidden = HiddenElements()
        try hidden.hide("#a", on: "example.com")
        try hidden.hide("#b", on: "example.com")
        try hidden.hide("#a", on: "news.example")
        let first = hidden.unhideAll(on: "example.com")
        let second = hidden.unhideAll(on: "example.com")
        #expect(first == 2)
        #expect(second == 0)
        #expect(hidden.sites == ["news.example": ["#a"]])
    }

    @Test func keepsTheNewestWhenASiteIsFull() throws {
        var hidden = HiddenElements()
        for index in 0...HiddenElements.maxPerSite { try hidden.hide("#e\(index)", on: "example.com") }
        let list = hidden.selectors(for: "example.com")
        #expect(list.count == HiddenElements.maxPerSite)
        #expect(list.first == "#e1")
        #expect(list.last == "#e\(HiddenElements.maxPerSite)")
    }

    @Test func refusesSelectorsThatCouldBreakTheStyleSheet() throws {
        for bad in ["", "   ", "a { color: red }", "#x}", "</style><script>", "a\nb", "#a /*", "#a */", "a[title=\"x", "a[title='x']:not(.b", "a)", "a\\{", String(repeating: "a", count: HiddenElements.maxSelectorLength + 1)] {
            #expect(throws: CommandError.self) { try HiddenElements.validated(bad) }
        }
        #expect(try HiddenElements.validated("body > main > div.promo:nth-of-type(2)") == "body > main > div.promo:nth-of-type(2)")
        #expect(try HiddenElements.validated("[data-testid=\"sheet\"]") == "[data-testid=\"sheet\"]")
        #expect(try HiddenElements.validated("a[title=\"(x]\"]:not([href])") == "a[title=\"(x]\"]:not([href])")
    }

    @Test func scriptAndUpdatesAreJSON() throws {
        var hidden = HiddenElements()
        try hidden.hide("a[href=\"/x\"]", on: "example.com")
        #expect(hidden.scriptVariable == #"var koruHiddenElements = {"example.com":["a[href=\"/x\"]"]};"# + "\n")
        #expect(hidden.update(for: "example.com") == #"{"example.com":["a[href=\"/x\"]"]}"#)
        #expect(hidden.update(for: "gone.org") == #"{"gone.org":[]}"#)
    }

    @Test func savedListRoundTrips() throws {
        var hidden = HiddenElements()
        try hidden.hide("#a", on: "localhost:8080")
        let decoded = try JSONDecoder().decode(HiddenElements.self, from: JSONEncoder().encode(hidden))
        #expect(decoded == hidden)
    }

    @Test func readsThePagesAnswers() throws {
        #expect(try HiddenElementAnswer(##"{"ok":true,"selector":"#ad"}"##) == .picked(selector: "#ad"))
        #expect(try HiddenElementAnswer(#"{"ok":true,"count":3}"#) == .matched(count: 3))
        #expect(try HiddenElementAnswer(#"{"ok":false,"cancelled":true}"#) == .cancelled)
        #expect(throws: CommandError.unavailable("That isn't a valid CSS selector.")) {
            try HiddenElementAnswer(#"{"ok":false,"error":"That isn't a valid CSS selector."}"#)
        }
        #expect(throws: CommandError.self) { try HiddenElementAnswer(nil) }
        #expect(throws: CommandError.self) { try HiddenElementAnswer(#"{"ok":true,"selector":"a{}"}"#) }
    }
}
