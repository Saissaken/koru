import Foundation
import Testing
@testable import BrowserCore

@Suite struct MenuItemStateTests {
    func state(_ id: CommandID, _ arguments: [String: CommandValue], _ context: MenuContext) -> MenuItemState {
        MenuItemState.state(for: CommandInvocation(id, arguments), in: context)
    }

    func state(_ id: CommandID, _ context: MenuContext) -> MenuItemState {
        state(id, [:], context)
    }

    // MARK: Back and forward

    @Test func backAndForwardFollowThePage() {
        let none = MenuContext()
        #expect(!state(.pageBack, none).isEnabled)
        #expect(!state(.pageForward, none).isEnabled)
        let both = MenuContext(canGoBack: true, canGoForward: true)
        #expect(state(.pageBack, both).isEnabled)
        #expect(state(.pageForward, both).isEnabled)
        let backOnly = MenuContext(canGoBack: true)
        #expect(state(.pageBack, backOnly).isEnabled)
        #expect(!state(.pageForward, backOnly).isEnabled)
    }

    @Test func stopNeedsAPageLoading() {
        #expect(!state(.pageStop, MenuContext()).isEnabled)
        #expect(state(.pageStop, MenuContext(isLoading: true)).isEnabled)
    }

    // MARK: Split view

    @Test func splitCommandsNeedASplit() {
        let none = MenuContext(tabCount: 2)
        #expect(!state(.splitClose, none).isEnabled)
        #expect(!state(.splitSwap, none).isEnabled)
        #expect(!state(.splitFocusOther, none).isEnabled)
        #expect(state(.splitOpen, none).isEnabled)
        #expect(state(.splitAdd, none).isEnabled)
    }

    @Test func focusOtherSideNeedsTheSplitOnScreen() {
        let offScreen = MenuContext(isSplitOpen: true, isSplitOnScreen: false, tabCount: 3)
        #expect(state(.splitClose, offScreen).isEnabled)
        #expect(state(.splitSwap, offScreen).isEnabled)
        #expect(!state(.splitFocusOther, offScreen).isEnabled)
        #expect(!state(.splitResize, offScreen).isEnabled)
        let onScreen = MenuContext(isSplitOpen: true, isSplitOnScreen: true, tabCount: 3)
        #expect(state(.splitFocusOther, onScreen).isEnabled)
        #expect(state(.splitResize, onScreen).isEnabled)
    }

    // MARK: Tab by position

    @Test func tabItemsNeedThatManyTabs() {
        let three = MenuContext(tabCount: 3)
        for position in 1...3 {
            #expect(state(.tabsSelectPosition, ["position": .integer(position)], three).isEnabled)
        }
        for position in 4...8 {
            #expect(!state(.tabsSelectPosition, ["position": .integer(position)], three).isEnabled)
        }
    }

    @Test func lastTabNeedsAnyTab() {
        #expect(state(.tabsSelectPosition, ["position": .integer(9)], MenuContext(tabCount: 1)).isEnabled)
        #expect(!state(.tabsSelectPosition, ["position": .integer(9)], MenuContext(tabCount: 0)).isEnabled)
    }

    @Test func tabItemWithoutAValidPositionIsDisabled() {
        let many = MenuContext(tabCount: 20)
        #expect(!state(.tabsSelectPosition, [:], many).isEnabled)
        #expect(!state(.tabsSelectPosition, ["position": .integer(0)], many).isEnabled)
        #expect(!state(.tabsSelectPosition, ["position": .integer(10)], many).isEnabled)
    }

    // MARK: Profile by position

    @Test func profileItemsShowNamesAndCheckTheActiveOne() {
        let context = MenuContext(profileNames: ["Personal", "Work"], activeProfileIndex: 1)
        let first = state(.profilesSwitchPosition, ["position": .integer(1)], context)
        #expect(first == MenuItemState(isEnabled: true, title: .name("Personal"), isChecked: false))
        let second = state(.profilesSwitchPosition, ["position": .integer(2)], context)
        #expect(second == MenuItemState(isEnabled: true, title: .name("Work"), isChecked: true))
    }

    @Test func profileItemsPastTheLastProfileAreDisabled() {
        let context = MenuContext(profileNames: ["Personal", "Work"], activeProfileIndex: 0)
        let third = state(.profilesSwitchPosition, ["position": .integer(3)], context)
        #expect(!third.isEnabled)
        #expect(!third.isChecked)
        #expect(third.title == .english("Profile 3"))
        #expect(!state(.profilesSwitchPosition, [:], context).isEnabled)
    }

    // MARK: Sidebar

    @Test func sidebarToggleSaysWhatItWillDo() {
        #expect(state(.sidebarToggle, MenuContext(isSidebarVisible: true)).title == .english("Hide Sidebar"))
        #expect(state(.sidebarToggle, MenuContext(isSidebarVisible: false)).title == .english("Show Sidebar"))
        #expect(state(.sidebarToggle, MenuContext(isSidebarVisible: false)).isEnabled)
    }

    // MARK: Everything else

    @Test func otherCommandsStayEnabledAndUnchanged() {
        for id: CommandID in [.tabsNew, .tabsReopen, .tabsCopyLink, .historyClear, .pageReload, .siteInfo, .profilesNew] {
            #expect(state(id, MenuContext()) == MenuItemState())
        }
    }
}
