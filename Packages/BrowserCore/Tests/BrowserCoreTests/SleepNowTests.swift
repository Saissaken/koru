import Foundation
import Testing
@testable import BrowserCore

@Suite struct SleepNowTests {
    let now = Date(timeIntervalSince1970: 10_000)

    /// Three tabs, used a, b, c in that order: c is on screen.
    func list() -> (TabList, a: Tab.ID, b: Tab.ID, c: Tab.ID) {
        var tabs = TabList()
        let a = tabs.open(Tab(), at: now.addingTimeInterval(-300))
        let b = tabs.open(Tab(), at: now.addingTimeInterval(-200))
        let c = tabs.open(Tab(), at: now.addingTimeInterval(-100))
        return (tabs, a, b, c)
    }

    @Test func othersSkipsKeptOnScreenAsleepAndProtected() {
        let (tabs, a, b, c) = list()
        let all: Set = [a, b, c]
        #expect(SleepNow.others(than: c, in: tabs, awake: all) == [a, b])
        #expect(SleepNow.others(than: a, in: tabs, awake: all) == [b])
        #expect(SleepNow.others(than: c, in: tabs, awake: [b, c]) == [b])
        #expect(SleepNow.others(than: c, in: tabs, awake: all, protected: [a]) == [b])
    }

    @Test func othersSparesTheWholeSplit() {
        var (tabs, a, b, c) = list()
        let opened = tabs.openSplit(with: a, at: now)
        #expect(opened)
        #expect(SleepNow.others(than: c, in: tabs, awake: [a, b, c]) == [b])
    }

    @Test func aTabOffScreenSleepsWhereItIs() {
        let (tabs, a, _, _) = list()
        #expect(SleepNow.before(sleeping: a, in: tabs) == .nothing)
    }

    @Test func theTabOnScreenHandsOverToTheLastUsed() {
        let (tabs, _, b, c) = list()
        #expect(SleepNow.before(sleeping: c, in: tabs) == .show(b))
    }

    @Test func theOnlyTabStaysAwake() {
        var tabs = TabList()
        let only = tabs.open(Tab(), at: now)
        #expect(SleepNow.before(sleeping: only, in: tabs) == .keepAwake)
    }

    @Test func aTabInTheSplitOnScreenEndsTheSplit() {
        var (tabs, a, _, c) = list()
        let opened = tabs.openSplit(with: a, at: now)
        #expect(opened)
        // c is selected: the partner fills the window.
        #expect(SleepNow.before(sleeping: c, in: tabs) == .leaveSplit(show: a))
        // a is the partner: the selected tab stays.
        #expect(SleepNow.before(sleeping: a, in: tabs) == .leaveSplit(show: c))
    }
}
