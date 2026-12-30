import Testing
@testable import BrowserCore

@Suite struct SidebarRoomTests {
    @Test func aLongPinnedListShowsWholeWhileTheOpenTabsLeaveRoom() {
        // More than half the height, and still nothing to scroll.
        #expect(SidebarRoom.pinned(needs: 450, everyday: 170, free: 700) == 450)
        #expect(SidebarRoom.pinned(needs: 530, everyday: 170, free: 700) == 530)
    }

    @Test func pinnedTabsTakeWhatAShortOpenListLeaves() {
        #expect(SidebarRoom.pinned(needs: 900, everyday: 170, free: 700) == 530)
    }

    @Test func aShortPinnedListStaysWholeOverALongOpenList() {
        #expect(SidebarRoom.pinned(needs: 200, everyday: 2000, free: 700) == 200)
    }

    @Test func twoLongListsGetHalfEach() {
        #expect(SidebarRoom.pinned(needs: 900, everyday: 2000, free: 700) == 350)
    }

    @Test func noRoomIsNeverNegative() {
        #expect(SidebarRoom.pinned(needs: 900, everyday: 100, free: -50) == 0)
        #expect(SidebarRoom.pinned(needs: -2, everyday: 100, free: 700) == 0)
    }
}
