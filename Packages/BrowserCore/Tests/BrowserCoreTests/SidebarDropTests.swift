import Foundation
import Testing
@testable import BrowserCore

@Suite struct SidebarDropTests {
    @Test func linksAndFilesOpen() throws {
        let page = try #require(URL(string: "https://example.com/a"))
        let file = URL(fileURLWithPath: "/tmp/notes.pdf")
        #expect(SidebarDrop.openable([.url(page), .url(file)]) == ["https://example.com/a", "file:///tmp/notes.pdf"])
    }

    @Test func otherSchemesAreSkipped() throws {
        let script = try #require(URL(string: "javascript:alert(1)"))
        let mail = try #require(URL(string: "mailto:someone@example.com"))
        #expect(SidebarDrop.openable([.url(script), .url(mail)]).isEmpty)
    }

    @Test func textIsOneSearch() {
        #expect(SidebarDrop.openable([.text("  swift\nconcurrency  ")]) == ["swift concurrency"])
    }

    @Test func blanksAndRepeatsSkipped() {
        #expect(SidebarDrop.openable([.text("   "), .text("cats"), .text("cats")]) == ["cats"])
    }

    @Test func capped() {
        let items = (1...30).map { SidebarDrop.Item.text("query \($0)") }
        #expect(SidebarDrop.openable(items).count == SidebarDrop.maxTabs)
    }
}
