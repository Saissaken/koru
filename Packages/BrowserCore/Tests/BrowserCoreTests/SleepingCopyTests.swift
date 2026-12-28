import Foundation
import Testing
@testable import BrowserCore

@Suite struct SleepingCopyTests {
    private let file = URL(fileURLWithPath: "/tmp/copy.pdf")

    @Test func scrollFractionStaysBetweenTopAndBottom() {
        #expect(SleepingCopy.scrollFraction(scrollY: 500, documentHeight: 2000) == 0.25)
        #expect(SleepingCopy.scrollFraction(scrollY: -40, documentHeight: 2000) == 0, "rubber-band scrolling above the top")
        #expect(SleepingCopy.scrollFraction(scrollY: 3000, documentHeight: 2000) == 1)
        #expect(SleepingCopy.scrollFraction(scrollY: 10, documentHeight: 0) == 0)
        #expect(SleepingCopy.scrollFraction(scrollY: .nan, documentHeight: 100) == 0)
    }

    @Test func readsThePagesAnswer() {
        #expect(SleepingCopy.scrollFraction(fromAnswer: "1000 4000") == 0.25)
        #expect(SleepingCopy.scrollFraction(fromAnswer: "12.5 100") == 0.125)
        #expect(SleepingCopy.scrollFraction(fromAnswer: nil) == 0, "a page that didn't answer opens at the top")
        #expect(SleepingCopy.scrollFraction(fromAnswer: "oops") == 0)
    }

    @Test func opensWhereThePageWasScrolled() {
        let top = SleepingCopy(url: nil, scrollFraction: 0, file: file)
        #expect(top.top(inPageOfHeight: 3000) == 3000, "PDF coordinates start at the bottom")
        let halfway = SleepingCopy(url: nil, scrollFraction: 0.5, file: file)
        #expect(halfway.top(inPageOfHeight: 3000) == 1500)
    }

    @Test func endsWhenThePageGoesElsewhere() throws {
        let copy = SleepingCopy(url: try #require(URL(string: "https://example.com/news?id=4#top")), scrollFraction: 0, file: file)
        #expect(copy.matches(nil), "the reload hasn't said its address yet")
        #expect(copy.matches(URL(string: "https://example.com/news?id=4")))
        #expect(copy.matches(URL(string: "https://example.com/news?id=4#comments")))
        #expect(!copy.matches(URL(string: "https://example.com/login")))
        #expect(!copy.matches(URL(string: "https://example.com/news?id=5")))
    }

    @Test func oneFileATab() {
        let tab = UUID()
        #expect(SleepingCopy.fileName(for: tab) == tab.uuidString + ".pdf")
    }

    /// DATA2-1: each profile's copies have a folder of their own, which goes with the profile.
    @Test func eachProfileHasItsOwnFolder() {
        let caches = URL(fileURLWithPath: "/tmp/Caches", isDirectory: true)
        let profile = UUID()
        let folder = SleepingCopy.folder(inCaches: caches, profile: profile)
        #expect(folder.path == "/tmp/Caches/SleepingTabs/\(profile.uuidString)")
        #expect(folder != SleepingCopy.folder(inCaches: caches, profile: UUID()))
    }

    @Test func showLivePageIsACommandForPeople() throws {
        let descriptor = try #require(CommandCatalog.builtIn.first { $0.id == .tabsShowLivePage })
        #expect(!descriptor.availableToAgents)
    }
}
