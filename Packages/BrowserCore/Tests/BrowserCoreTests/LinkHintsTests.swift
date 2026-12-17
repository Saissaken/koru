import Foundation
import Testing
@testable import BrowserCore

@Suite struct LinkHintsTests {
    @Test func labelsAreShortUniqueAndNeverPrefixes() {
        #expect(LinkHints.labels(count: 3) == ["f", "j", "d"])
        #expect(LinkHints.labels(count: 0).isEmpty)
        let many = LinkHints.labels(count: 300)
        #expect(many.count == 300 && Set(many).count == 300)
        #expect(many.allSatisfy { $0.count == 2 })
        for label in many.prefix(40) {
            #expect(!many.contains { $0 != label && $0.hasPrefix(label) })
        }
        #expect(LinkHints.labels(count: 27).allSatisfy { $0.count == 2 })
        #expect(LinkHints.labels(count: 26).allSatisfy { $0.count == 1 })
    }

    @Test func labelSetsForThePage() throws {
        let sets = try JSONDecoder().decode([String: [String]].self, from: Data(LinkHints.labelSetsJSON.utf8))
        #expect(sets["1"]?.count == 26 && sets["2"]?.count == LinkHints.maxHints)
        #expect(sets["2"]?.allSatisfy { $0.count == 2 } == true)
    }

    @Test func readsTheScriptsAnswer() throws {
        #expect(try LinkHints.Answer(#"{"result":"clicked"}"#) == .clicked)
        #expect(try LinkHints.Answer(#"{"result":"cancelled"}"#) == .cancelled)
        #expect(try LinkHints.Answer(#"{"result":"nothing"}"#) == .nothing)
        #expect(try LinkHints.Answer(#"{"result":"open","url":"https://example.com/a"}"#) == .open(URL(string: "https://example.com/a")!))
        // Never opens something that isn't a web page in a new tab.
        #expect(try LinkHints.Answer(#"{"result":"open","url":"javascript:alert(1)"}"#) == .cancelled)
        #expect(throws: CommandError.self) { try LinkHints.Answer(nil) }
    }
}
