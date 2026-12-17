import Foundation
import Testing
@testable import BrowserCore

/// Resizing a split from the keyboard, and where a drag gives a haptic tick.
@Suite struct SplitResizeTests {
    func split(_ count: Int, widths: [Double]? = nil) throws -> TabSplit {
        try #require(TabSplit(ids: (0..<count).map { _ in UUID() }, widths: widths))
    }

    @Test func keyboardMovesTheFocusedTabsRightEdgeOrTheLastTabsLeftEdge() throws {
        let three = try split(3)
        #expect(three.divider(besideTabAt: 0) == 1)
        #expect(three.divider(besideTabAt: 1) == 2)
        #expect(three.divider(besideTabAt: 2) == 2)
        #expect(three.divider(besideTabAt: 3) == nil)
        #expect(try split(2).divider(besideTabAt: 1) == 1)
    }

    @Test func balancedPositionIsTheMiddleOfTheTwoTabsBesideIt() throws {
        #expect(try split(2, widths: [0.3, 0.7]).balancedPosition(ofDivider: 1) == 0.5)
        let three = try split(3, widths: [0.2, 0.5, 0.3])
        #expect(abs((three.balancedPosition(ofDivider: 2) ?? 0) - 0.6) < 1e-9)
        #expect(three.balancedPosition(ofDivider: 0) == nil)
        #expect(three.balancedPosition(ofDivider: 3) == nil)
    }

    @Test func dragTicksWhenItReachesOrPassesTheMiddle() throws {
        let left = try split(2, widths: [0.4, 0.6])
        #expect(left.reachesBalance(movingDivider: 1, to: 0.55))
        #expect(left.reachesBalance(movingDivider: 1, to: 0.5))
        #expect(!left.reachesBalance(movingDivider: 1, to: 0.45))
        #expect(!left.reachesBalance(movingDivider: 1, to: 0.3))
        let right = try split(2, widths: [0.7, 0.3])
        #expect(right.reachesBalance(movingDivider: 1, to: 0.4))
        #expect(!right.reachesBalance(movingDivider: 1, to: 0.8))
    }

    @Test func leavingTheMiddleDoesNotTick() throws {
        let even = try split(2)
        #expect(!even.reachesBalance(movingDivider: 1, to: 0.6))
        #expect(!even.reachesBalance(movingDivider: 1, to: 0.4))
    }

    @Test func noTickForAMissingDividerOrABadPlace() throws {
        let two = try split(2, widths: [0.4, 0.6])
        #expect(!two.reachesBalance(movingDivider: 2, to: 0.6))
        #expect(!two.reachesBalance(movingDivider: 1, to: .nan))
    }

    @Test func clampedDragStillTicksWhenItCrosses() throws {
        // The divider can't go past 80 %, but a fast drag from 30 % to 99 % still passes the middle.
        #expect(try split(2, widths: [0.3, 0.7]).reachesBalance(movingDivider: 1, to: 0.99))
    }
}
