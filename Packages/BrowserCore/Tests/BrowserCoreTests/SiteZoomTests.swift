import Foundation
import Testing
@testable import BrowserCore

@Suite struct SiteZoomTests {
    @Test func remembersEachSite() {
        var store = SiteZoomStore()
        #expect(store.zoom(for: "example.com") == 1)
        #expect(store.zoom(for: nil) == 1)
        store.set(1.25, for: "example.com")
        #expect(store.zoom(for: "example.com") == 1.25)
        #expect(store.zoom(for: "other.example") == 1, "other sites keep 100%")
    }

    @Test func hundredPercentIsForgotten() {
        var store = SiteZoomStore()
        store.set(1.5, for: "example.com")
        store.set(1, for: "example.com")
        #expect(store.sites.isEmpty)
        store.set(0.9, for: "a.example")
        store.reset("a.example")
        #expect(store.sites.isEmpty)
    }

    @Test func stepsStayRoundAndInRange() {
        var zoom = 1.0
        for _ in 0..<3 { zoom = SiteZoomStore.stepped(zoom, by: 1) }
        #expect(zoom == 1.3, "three steps are exactly 130%, without floating point drift")
        #expect(SiteZoomStore.stepped(3, by: 1) == 3)
        #expect(SiteZoomStore.stepped(0.5, by: -1) == 0.5)
        #expect(SiteZoomStore.clamped(.nan) == 1)
        #expect(SiteZoomStore.clamped(10) == 3)
    }

    @Test func percent() {
        #expect(SiteZoomStore.percent(1.25) == 125)
        #expect(SiteZoomStore.percent(0.9) == 90)
    }

    @Test func survivesSaving() throws {
        var store = SiteZoomStore()
        store.set(1.1, for: "example.com")
        let data = try JSONEncoder().encode(store)
        #expect(try JSONDecoder().decode(SiteZoomStore.self, from: data) == store)
    }
}
