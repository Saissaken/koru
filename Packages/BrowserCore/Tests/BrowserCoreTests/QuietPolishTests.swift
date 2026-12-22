import Foundation
import Testing
@testable import BrowserCore

@Suite struct MediaFocusTests {
    let a = UUID(), b = UUID()

    @Test func followsTheTabThatPlayedLast() {
        var focus = MediaFocus()
        #expect(focus.target == nil)
        focus.update(a, isPlaying: true)
        focus.update(b, isPlaying: true)
        #expect(focus.target == b)
        #expect(focus.playing == [a, b])
    }

    @Test func pausedTabStaysInChargeSoPlayResumesIt() {
        var focus = MediaFocus()
        focus.update(a, isPlaying: true)
        focus.update(a, isPlaying: false)
        #expect(focus.target == a)
        #expect(!focus.isPlaying(a))
    }

    @Test func pausingOneWhileAnotherPlaysMovesToTheOneYouHear() {
        var focus = MediaFocus()
        focus.update(a, isPlaying: true)
        focus.update(b, isPlaying: true)
        focus.update(b, isPlaying: false)
        #expect(focus.target == a)
    }

    @Test func closedTabsAreForgotten() {
        var focus = MediaFocus()
        focus.update(a, isPlaying: true)
        focus.update(b, isPlaying: true)
        focus.keep(only: [a])
        #expect(focus.target == a)
        #expect(focus.playing == [a])
        focus.forget(a)
        #expect(focus.target == nil)
    }
}

@Suite struct BackForwardMenuTests {
    let one = URL(string: "https://one.example/")!
    let two = URL(string: "https://two.example/page")!

    @Test func offsetsCountFromTheCurrentPage() {
        let (back, forward) = BackForwardMenu.entries(back: [("One", one), ("Two", two)], forward: [("Next", two)])
        #expect(back.map(\.offset) == [-1, -2])
        #expect(back.map(\.title) == ["One", "Two"])
        #expect(forward.map(\.offset) == [1])
    }

    @Test func untitledPagesShowTheirAddress() {
        let (back, _) = BackForwardMenu.entries(back: [("  ", two)], forward: [])
        #expect(back.first?.title == "two.example/page")
    }

    @Test func longHistoryIsCapped() {
        let pages = Array(repeating: (title: "Page", url: one), count: 50)
        let (back, _) = BackForwardMenu.entries(back: pages, forward: [])
        #expect(back.count == BackForwardMenu.maxItems)
        #expect(back.last?.offset == -BackForwardMenu.maxItems)
    }

    @Test func commandClickOpensThatPageInANewTabBesideThisOne() {
        let entries = BackForwardMenu.entries(back: [("One", one)], forward: [("Next", two)])
        let container = UUID()
        let current = Tab(url: URL(string: "https://now.example/"), title: "Now", folder: "Work", containerID: container)
        let back = BackForwardMenu.newTab(at: -1, in: entries, from: current)
        #expect(back?.url == one)
        #expect(back?.title == "One")
        #expect(back?.folder == "Work")
        #expect(back?.containerID == container)
        #expect(back?.id != current.id)
        #expect(BackForwardMenu.newTab(at: 1, in: entries, from: current)?.url == two)
        #expect(BackForwardMenu.newTab(at: -2, in: entries, from: current) == nil)
        #expect(BackForwardMenu.newTab(at: 0, in: entries, from: current) == nil)
    }
}

@Suite struct LinkPreviewTests {
    let t0 = Date(timeIntervalSince1970: 0)
    let one = URL(string: "https://one.example/a")!
    let two = URL(string: "https://two.example/b")!

    @Test func waitsBeforeShowing() {
        var preview = LinkPreview()
        preview.hover(one, at: t0)
        #expect(preview.text == nil)
        preview.tick(at: t0.addingTimeInterval(0.1))
        #expect(preview.text == nil)
        preview.tick(at: t0.addingTimeInterval(LinkPreview.showDelay))
        #expect(preview.text == "one.example/a")
    }

    @Test func sweepingAcrossLinksShowsNothing() {
        var preview = LinkPreview()
        preview.hover(one, at: t0)
        preview.hover(nil, at: t0.addingTimeInterval(0.1))
        #expect(preview.deadline == nil)
        preview.tick(at: t0.addingTimeInterval(1))
        #expect(preview.text == nil)
    }

    @Test func movingBetweenLinksDoesNotFlicker() {
        var preview = LinkPreview()
        preview.hover(one, at: t0)
        preview.tick(at: t0.addingTimeInterval(1))
        // Off the first link, onto the second before the hide delay: it never disappears.
        preview.hover(nil, at: t0.addingTimeInterval(1.0))
        preview.tick(at: t0.addingTimeInterval(1.1))
        #expect(preview.text == "one.example/a")
        preview.hover(two, at: t0.addingTimeInterval(1.1))
        #expect(preview.text == "two.example/b")
        #expect(preview.deadline == nil)
    }

    @Test func hidesAfterLeavingLinks() {
        var preview = LinkPreview()
        preview.hover(one, at: t0)
        preview.tick(at: t0.addingTimeInterval(1))
        preview.hover(nil, at: t0.addingTimeInterval(2))
        preview.tick(at: t0.addingTimeInterval(2 + LinkPreview.hideDelay))
        #expect(preview.text == nil)
    }

    @Test func scriptLinksShowNothing() {
        var preview = LinkPreview()
        preview.hover(URL(string: "javascript:void(0)")!, at: t0)
        preview.tick(at: t0.addingTimeInterval(1))
        #expect(preview.text == nil)
    }

    @Test func addressesReadLikeText() {
        #expect(LinkPreview.text(for: URL(string: "https://www.example.com/")!) == "example.com")
        #expect(LinkPreview.text(for: URL(string: "https://example.com/caf%C3%A9%20menu?q=1")!) == "example.com/café menu?q=1")
        #expect(LinkPreview.text(for: URL(string: "http://example.com/x")!) == "http://example.com/x")
        #expect(LinkPreview.text(for: URL(string: "mailto:someone@example.com")!) == "mailto:someone@example.com")
    }

    @Test func siteIsNeverDisguised() {
        // A decoded "/" before the @ would read as google.com.
        let tricky = URL(string: "https://google.com%2F@evil.example/")!
        #expect(LinkPreview.text(for: tricky) == tricky.absoluteString)
        // A right-to-left mark in the path stays encoded.
        #expect(LinkPreview.text(for: URL(string: "https://example.com/a%E2%80%AEfdp.exe")!) == "example.com/a%E2%80%AEfdp.exe")
    }
}
