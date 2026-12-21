import Foundation
import Testing
@testable import BrowserCore

@Suite struct TabNoteTests {
    @Test func notesAreTrimmedCutAndBlankIsNone() {
        #expect(TabNote.cleaned("  Read before Friday \n") == "Read before Friday")
        #expect(TabNote.cleaned(" \n ") == nil)
        #expect(TabNote.cleaned(nil) == nil)
        #expect(TabNote.cleaned(String(repeating: "a", count: 900))?.count == TabNote.maxLength)
        #expect(TabNote.oneLine("Call the bank\n\n  about the budget ") == "Call the bank · about the budget")
    }

    @Test func noteIsSavedAndOldTabsDecodeWithout() throws {
        let tab = Tab(url: URL(string: "https://example.com")!, title: "Example", note: " Compare prices ")
        #expect(tab.note == "Compare prices")
        let decoded = try JSONDecoder().decode(Tab.self, from: JSONEncoder().encode(tab))
        #expect(decoded.note == "Compare prices")
        let old = try JSONDecoder().decode(Tab.self, from: Data(#"{"id":"\#(UUID().uuidString)","title":"Old","lastActiveAt":0}"#.utf8))
        #expect(old.note == nil)
    }

    @Test func noteGoesAlongToAnotherProfile() {
        let tab = Tab(url: URL(string: "https://example.com")!, title: "Example", note: "For the trip")
        #expect(tab.movedToAnotherProfile().note == "For the trip")
    }
}
