import Foundation
import Testing
@testable import BrowserCore

@Suite struct PageScriptNameTests {
    @Test func namesAreValidIdentifiersAndNotTheOldOnes() {
        for _ in 0..<500 {
            let name = PageScriptName.random()
            #expect(name.count == 16)
            #expect(PageScriptName.isPlainIdentifier(name), "\(name)")
            #expect(!PageScriptName.retiredNames.contains(name))
        }
    }

    @Test func namesAreUnique() {
        let names = (0..<1_000).map { _ in PageScriptName.random() }
        #expect(Set(names).count == names.count)
    }

    @Test func identifierCheck() {
        #expect(PageScriptName.isPlainIdentifier("aB3"))
        #expect(!PageScriptName.isPlainIdentifier("3ab"))
        #expect(!PageScriptName.isPlainIdentifier(""))
        #expect(!PageScriptName.isPlainIdentifier("a-b"))
        #expect(!PageScriptName.isPlainIdentifier("a\"];alert(1);//"))
    }

    @Test func literalIsQuotedAndEscaped() {
        #expect(PageScriptName.literal("kAbc123") == "\"kAbc123\"")
        #expect(PageScriptName.literal("a\"b") == "\"a\\\"b\"")
    }
}
