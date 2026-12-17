import Foundation
import Testing
@testable import BrowserCore

@Suite struct SidebarEdgeDragTests {
    @Test(arguments: [
        (300.0, SidebarEdgeDrag.Result.width(300)),
        (500, .width(420)),
        // Between folding and the narrowest width: the narrowest width.
        (170, .width(200)),
        (140, .width(200)),
        (139, .icons),
        (84, .icons),
        (36, .icons),
        (35, .hidden),
        (-20, .hidden),
        (.nan, .width(240)),
    ])
    func lands(proposed: Double, result: SidebarEdgeDrag.Result) {
        #expect(SidebarEdgeDrag.result(for: proposed) == result)
    }

    @Test func foldedUnfoldsOnlyWellPastTheFold() {
        #expect(SidebarEdgeDrag.result(for: 150, folded: true) == .icons)
        #expect(SidebarEdgeDrag.result(for: 169, folded: true) == .icons)
        #expect(SidebarEdgeDrag.result(for: 170, folded: true) == .width(200))
        #expect(SidebarEdgeDrag.result(for: 150, folded: false) == .width(200))
        #expect(SidebarEdgeDrag.result(for: 20, folded: true) == .hidden)
    }

    @Test func iconsAreSavedAndKeepTheWidth() throws {
        var settings = BrowserSettings()
        settings.sidebarWidth = 310
        settings.sidebarShowsIcons = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.sidebarShowsIcons)
        #expect(decoded.sidebarWidth == 310)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).sidebarShowsIcons == false)
    }
}
