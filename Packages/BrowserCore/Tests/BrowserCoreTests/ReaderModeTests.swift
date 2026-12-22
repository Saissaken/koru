import Foundation
import Testing
@testable import BrowserCore

@Suite struct ReaderModeTests {
    @Test func commandIsForPeople() throws {
        let descriptor = try #require(CommandCatalog(CommandCatalog.everyCommand).descriptor(.readerToggle))
        #expect(descriptor.title == "Reader Mode")
        #expect(descriptor.showsInCommandBar)
        #expect(!descriptor.availableToAgents)
        #expect(descriptor.arguments.isEmpty)
        #expect(Set(["read", "article", "clean"]).isSubset(of: descriptor.keywords))
    }

    @Test func readsTheScriptsAnswers() {
        #expect(ReaderMode.Outcome(answer: #"{"state":"shown","title":"A Story"}"#) == .shown(title: "A Story"))
        #expect(ReaderMode.Outcome(answer: #"{"state":"shown"}"#) == .shown(title: ""))
        #expect(ReaderMode.Outcome(answer: #"{"state":"restore"}"#) == .restore)
        #expect(ReaderMode.Outcome(answer: #"{"state":"none"}"#) == .noArticle)
        #expect(ReaderMode.Outcome(answer: nil) == .noArticle)
        #expect(ReaderMode.Outcome(answer: "not json") == .noArticle)
    }

    @Test func messagesSayWhatHappened() {
        #expect(ReaderMode.message(for: .shown(title: "A Story")) == "Reader mode is on: A Story.")
        #expect(ReaderMode.message(for: .shown(title: "")) == "Reader mode is on.")
        #expect(ReaderMode.message(for: .restore) == "Reader mode is off.")
        #expect(ReaderMode.message(for: .noArticle).contains("No article"))
    }

    @Test func scriptChecksBeforeParsingAndWrapsTheEngine() throws {
        let script = ReaderMode.script(engine: "function Readability() {}")
        let check = try #require(script.range(of: "hasAttribute(\"\(ReaderMode.marker)\")"))
        let engine = try #require(script.range(of: "function Readability() {}"))
        let parse = try #require(script.range(of: "new Readability("))
        #expect(check.lowerBound < engine.lowerBound && engine.lowerBound < parse.lowerBound)
        #expect(script.contains("setAttribute(\"\(ReaderMode.marker)\""))
        #expect(script.contains("darkreader-lock"))
        #expect(script.contains("prefers-color-scheme: dark"))
    }
}
