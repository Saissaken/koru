import Foundation
import Testing
@testable import BrowserCore

@Suite struct SidebarSwipeTests {
    private func swipe(_ moves: [(Double, Double)], previous: Bool = true, next: Bool = true) -> SidebarSwipe {
        var swipe = SidebarSwipe(width: 240, hasPrevious: previous, hasNext: next)
        for (dx, dy) in moves { swipe.move(dx: dx, dy: dy) }
        return swipe
    }

    @Test func verticalScrollNeverSwitches() {
        let s = swipe([(2, 6), (40, 10), (-80, 0)])
        #expect(s.axis == .vertical)
        #expect(s.offset == 0)
        #expect(s.end(velocity: 2000) == .cancel)
    }

    @Test func diagonalStaysVertical() {
        #expect(swipe([(5, 4)]).axis == .vertical)
    }

    @Test func tinyMovesWaitToDecide() {
        let s = swipe([(2, 0), (2, 0)])
        #expect(s.axis == .undecided)
        #expect(s.offset == 0)
    }

    @Test func followsTheFingers() {
        let s = swipe([(-8, 0), (-30, 1)])
        #expect(s.axis == .horizontal)
        #expect(s.offset == -38)
    }

    @Test func fingersLeftGoToTheNextProfile() {
        let s = swipe([(-8, 0), (-70, 0)])
        #expect(s.armedStep == 1)
        #expect(s.end(velocity: 0) == .switchProfile(step: 1))
    }

    @Test func fingersRightGoToThePreviousProfile() {
        #expect(swipe([(8, 0), (70, 0)]).end(velocity: 0) == .switchProfile(step: -1))
    }

    @Test func shortSlowSwipeSpringsBack() {
        let s = swipe([(-8, 0), (-20, 0)])
        #expect(s.armedStep == nil)
        #expect(s.end(velocity: -100) == .cancel)
    }

    @Test func flickSwitchesEarly() {
        #expect(swipe([(-8, 0), (-20, 0)]).end(velocity: -900) == .switchProfile(step: 1))
    }

    @Test func flickBackCancels() {
        // Moved left far enough, then flicked back right while letting go.
        #expect(swipe([(-8, 0), (-30, 0)]).end(velocity: 900) == .cancel)
    }

    @Test func noProfileThereRubberBands() {
        let s = swipe([(-8, 0), (-400, 0)], next: false)
        #expect(s.offset < 0)
        #expect(-s.offset < 240)
        #expect(-s.offset < 120)
        #expect(s.end(velocity: -2000) == .cancel)
    }

    @Test func offsetNeverPassesTheWidth() {
        #expect(swipe([(-8, 0), (-900, 0)]).offset == -240)
    }

    @Test func rubberBandGrowsSlowly() {
        let a = SidebarSwipe.rubberBand(50, limit: 240)
        let b = SidebarSwipe.rubberBand(100, limit: 240)
        #expect(a > 0 && b > a && b < 100 && b - a < a)
        #expect(SidebarSwipe.rubberBand(-50, limit: 240) == -a)
    }

    @Test func neighborStopsAtTheEnds() {
        var list = ProfileList()
        let personal = list.activeID
        let work = list.add(Profile(name: "Work"))
        #expect(list.neighbor(1) == nil)
        #expect(list.neighbor(-1)?.id == personal)
        list.activate(personal)
        #expect(list.neighbor(1)?.id == work)
        #expect(list.neighbor(-1) == nil)
        #expect(list.neighbor(0) == nil)
    }
}
