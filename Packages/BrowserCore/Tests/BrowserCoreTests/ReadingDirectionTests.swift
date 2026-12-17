import Testing
@testable import BrowserCore

@Suite struct ReadingDirectionTests {
    @Test func leadingSidebarIsOnTheLeftOnlyLeftToRight() {
        #expect(SidebarPosition.leading.side(in: .leftToRight) == .left)
        #expect(SidebarPosition.trailing.side(in: .leftToRight) == .right)
        #expect(SidebarPosition.leading.side(in: .rightToLeft) == .right)
        #expect(SidebarPosition.trailing.side(in: .rightToLeft) == .left)
    }

    @Test func screenXMirrorsRightToLeft() {
        #expect(ReadingDirection.leftToRight.screenX(30, width: 100) == 30)
        #expect(ReadingDirection.rightToLeft.screenX(30, width: 100) == 70)
        #expect(ReadingDirection.rightToLeft.screenX(ReadingDirection.rightToLeft.screenX(30, width: 100), width: 100) == 30)
    }

    @Test func firstSpanStartsAtTheRightRightToLeft() {
        // Two cards 40 wide with a gap of 20: the first is on the left in English, on the right in Arabic.
        #expect(ReadingDirection.leftToRight.screenStart(0, length: 40, width: 100) == 0)
        #expect(ReadingDirection.rightToLeft.screenStart(0, length: 40, width: 100) == 60)
        #expect(ReadingDirection.rightToLeft.screenStart(60, length: 40, width: 100) == 0)
    }

    @Test func arrowKeysMoveADividerTheWayTheyPoint() {
        let left = CommandInvocation(.splitResize, ["by": .integer(-5)])
        #expect(left.forArrowKeys(in: .leftToRight) == left)
        #expect(left.forArrowKeys(in: .rightToLeft) == CommandInvocation(.splitResize, ["by": .integer(5)]))
        let even = CommandInvocation(.splitResize)
        #expect(even.forArrowKeys(in: .rightToLeft) == even)
        let other = CommandInvocation(.pageReload)
        #expect(other.forArrowKeys(in: .rightToLeft) == other)
    }
}
