import Foundation
import Testing
@testable import BrowserCore

@Suite struct TextViewerTests {
    private func format(_ type: String, _ address: String) -> TextViewer.Format? {
        TextViewer.format(contentType: type, url: URL(string: address))
    }

    @Test func mimeTypeNamesTheKind() {
        #expect(format("text/markdown", "https://example.com/notes") == TextViewer.Format(.markdown))
        #expect(format("application/json; charset=utf-8", "https://example.com/api") == TextViewer.Format(.json))
        #expect(format("application/vnd.api+json", "https://example.com/api") == TextViewer.Format(.json))
        #expect(format("text/csv", "https://example.com/export") == TextViewer.Format(.csv))
        #expect(format("text/tab-separated-values", "https://example.com/data") == TextViewer.Format(.tsv))
    }

    @Test func extensionDecidesForPlainTextAndFiles() {
        #expect(format("text/plain", "https://example.com/README.md") == TextViewer.Format(.markdown))
        #expect(format("text/plain", "https://example.com/data.JSON") == TextViewer.Format(.json))
        #expect(format("text/plain", "file:///Users/someone/table.tsv") == TextViewer.Format(.tsv))
        #expect(format("text/plain", "https://example.com/main.swift?raw=1") == TextViewer.Format(.code, language: "swift"))
        #expect(format("application/octet-stream", "file:///tmp/script.py") == TextViewer.Format(.code, language: "python"))
        #expect(format("text/plain", "https://example.com/notes.txt") == nil)
        #expect(format("text/plain", "https://example.com/") == nil)
    }

    @Test func htmlIsNeverFormatted() {
        #expect(format("text/html", "https://example.com/readme.md") == nil)
        #expect(format("application/xhtml+xml", "https://example.com/data.json") == nil)
    }

    @Test func rulesJSONCarriesEveryRule() throws {
        struct Rules: Decodable {
            var mime: [String: String]
            var ext: [String: [String]]
            var max: Int
        }
        let rules = try JSONDecoder().decode(Rules.self, from: Data(TextViewer.rulesJSON.utf8))
        #expect(rules.mime["application/json"] == "json")
        #expect(rules.ext["md"] == ["markdown"])
        #expect(rules.ext["rs"] == ["code", "rust"])
        #expect(rules.max == TextViewer.maxCharacters)
        #expect(rules.ext.count == TextViewer.extensions.count)
    }

    @Test func eachExtensionHasOneLanguage() {
        let names = TextViewer.languages.values.flatMap { $0 }
        #expect(names.count == Set(names).count)
    }

    @Test func answerIsReadOrExplained() throws {
        #expect(try TextViewer.Answer("raw") == .raw)
        #expect(try TextViewer.Answer("formatted") == .formatted)
        #expect(throws: CommandError.self) { try TextViewer.Answer(nil) }
        #expect(throws: CommandError.self) { try TextViewer.Answer("other") }
    }
}
