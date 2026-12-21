import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabLinksTests {
    let swift = TabLinks.Link(title: "Swift", url: URL(string: "https://swift.org/")!)

    @Test func oneLinkIsPlainSeveralAreAList() {
        #expect(TabLinks.markdown([swift]) == "[Swift](https://swift.org/)")
        let docs = TabLinks.Link(title: "Docs", url: URL(string: "https://example.com/docs")!)
        #expect(TabLinks.markdown([swift, docs]) == "- [Swift](https://swift.org/)\n- [Docs](https://example.com/docs)")
        #expect(TabLinks.markdown([]).isEmpty)
    }

    @Test func escapesWhatWouldBreakTheLink() {
        let odd = TabLinks.Link(title: "A [draft] \\ note\nsecond", url: URL(string: "https://en.wikipedia.org/wiki/Swift_(language)")!)
        #expect(TabLinks.markdown([odd]) == #"[A \[draft\] \\ note second](https://en.wikipedia.org/wiki/Swift_%28language%29)"#)
        let untitled = TabLinks.Link(title: "", url: URL(string: "https://example.com/a")!)
        #expect(TabLinks.markdown([untitled]) == "[example.com](https://example.com/a)")
    }

    @Test func linksSkipBlankTabsAndUseTheTabsName() {
        let named = Tab(url: URL(string: "https://swift.org/")!, title: "Swift.org", customTitle: "Swift home")
        let blank = Tab(url: nil, title: "")
        #expect(TabLinks.links([named, blank]) == [TabLinks.Link(title: "Swift home", url: URL(string: "https://swift.org/")!)])
    }

    @Test func fileNamesAreCleanAndUnique() {
        let slash = TabLinks.Link(title: "  Pull/Request: #12\n", url: URL(string: "https://github.com/x")!)
        let hidden = TabLinks.Link(title: ".env tips", url: URL(string: "https://example.com/")!)
        let empty = TabLinks.Link(title: "", url: URL(string: "https://example.com/")!)
        let long = TabLinks.Link(title: String(repeating: "a", count: 200), url: URL(string: "https://example.com/")!)
        let names = TabLinks.fileNames(for: [slash, swift, swift, hidden, empty, long], taken: ["SWIFT.webloc"])
        #expect(names[0] == "Pull Request #12.webloc")
        #expect(names[1] == "Swift 2.webloc")
        #expect(names[2] == "Swift 3.webloc")
        #expect(names[3] == "env tips.webloc")
        #expect(names[4] == "example.com.webloc")
        #expect(names[5] == String(repeating: "a", count: TabLinks.maxNameLength) + ".webloc")
    }

    @Test func weblocHoldsTheAddress() throws {
        let data = try TabLinks.webloc(swift.url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        #expect(plist?["URL"] as? String == "https://swift.org/")
        #expect(plist?.count == 1)
    }
}
