import Foundation
import Testing
@testable import BrowserCore

@Suite struct SearchEngineTests {
    @Test func builtInEnginesHaveUniqueIDs() {
        #expect(Set(SearchEngine.builtIn.map(\.id)).count == SearchEngine.builtIn.count)
    }

    @Test(arguments: [
        (SearchEngine.brave, "https://search.brave.com/search?q=c%2B%2B%20tips"),
        (SearchEngine.kagi, "https://kagi.com/search?q=c%2B%2B%20tips"),
        (SearchEngine.startpage, "https://www.startpage.com/sp/search?query=c%2B%2B%20tips"),
        (SearchEngine.ecosia, "https://www.ecosia.org/search?q=c%2B%2B%20tips"),
    ])
    func privateEnginesBuildTheirSearchAddress(engine: SearchEngine, expected: String) {
        #expect(engine.url(for: "c++ tips")?.absoluteString == expected)
    }

    @Test func aSavedChoiceSurvivesDecoding() throws {
        var settings = BrowserSettings()
        settings.searchEngine = .startpage
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.searchEngine == .startpage)
    }
}
