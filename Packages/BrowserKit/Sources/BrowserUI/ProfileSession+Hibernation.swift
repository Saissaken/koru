import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Tabs going to sleep and the pages that stay awake.
extension ProfileSession {
    /// Puts idle tabs to sleep. A sleeping tab keeps its place, title and address and reloads when you open it.
    func hibernateIdleTabs(after minutes: Int, keepSelected: Bool, protecting kept: Set<Tab.ID> = [], pressure: Hibernation.Pressure = .normal, now: Date = Date()) async {
        guard minutes > 0 else { return }
        // Only the tabs that would sleep are asked whether they play sound: each question is a
        // round trip to a web content process. A busy one is spared and the next in line asked.
        var busy: Set<Tab.ID> = kept
        var asked: Set<Tab.ID> = []
        while true {
            let sleepers = Hibernation.tabsToHibernate(in: tabs, awake: Set(pages.keys), protected: busy, after: minutes, keepSelected: keepSelected, pressure: pressure, now: now)
            let unasked = sleepers.filter { !asked.contains($0) }
            if unasked.isEmpty {
                // Short of memory, tabs sleep without a copy of their page.
                await sleep(sleepers, sparingOnScreen: keepSelected, keepingCopies: pressure == .normal)
                return
            }
            for id in unasked {
                asked.insert(id)
                if let page = pages[id], await FlowTrace.hibernation.measureWait("busy question", { await page.isBusy() }) { busy.insert(id) }
            }
        }
    }

    /// Puts tabs to sleep now: idle ones, or the ones `tabs.sleep` and `tabs.sleepOthers` name.
    /// With `sparingOnScreen`, a tab that came on screen meanwhile stays awake. With `keepingCopies`,
    /// each keeps a static copy of its page to show when it's opened again (`SleepingCopies`).
    /// - Returns: how many went to sleep.
    @discardableResult
    func sleep(_ ids: [Tab.ID], sparingOnScreen: Bool = true, keepingCopies: Bool = true) async -> Int {
        // Sign-ins some sites keep in the tab itself come back when it wakes. Every tab's storage
        // is read first, and the pages go only after: one change, so the window redraws once
        // rather than once a tab between the reads (which made each read wait for a redraw).
        var leaving: [(id: Tab.ID, page: PageController, snapshot: SessionStorageSnapshot?)] = []
        for id in ids {
            guard let page = pages[id] else { continue }
            let snapshot = await FlowTrace.hibernation.measureWait("sessionStorage snapshot") { await page.sessionStorageSnapshot() }
            leaving.append((id, page, snapshot))
        }
        var slept = 0
        for (id, page, snapshot) in leaving {
            // The tab may have closed, or come on screen, while storage was read.
            guard pages[id] === page, !(sparingOnScreen && tabs.visibleInEveryWindow.contains(id)) else { continue }
            if let snapshot { sessionStorageSnapshots[id] = snapshot }
            discardPage(id)
            if keepingCopies { FlowTrace.hibernation.measure("copy enqueue") { sleepingCopies.take(page, for: id) } }
            slept += 1
        }
        // Each web view is freed on a turn of the main thread of its own (several ms each), so
        // putting many tabs to sleep never makes one long hitch.
        while !leaving.isEmpty {
            FlowTrace.hibernation.measure("page release") { _ = leaving.removeLast() }
            await Task.yield()
        }
        return slept
    }

    /// Of `ids`, the awake tabs you'd notice going to sleep: playing media, using the camera or
    /// microphone, or holding text you haven't sent.
    func busyTabs(among ids: [Tab.ID]) async -> Set<Tab.ID> {
        var busy: Set<Tab.ID> = []
        for id in ids {
            if let page = pages[id], await page.isBusy() { busy.insert(id) }
        }
        return busy
    }

    /// The tabs with a live page, not asleep.
    var awakeIDs: Set<Tab.ID> { Set(pages.keys) }

    /// Pages an agent opened run at full speed while hidden; once no agent works, they're
    /// throttled like any other hidden page, until an agent starts again.
    func throttleHiddenPages() {
        for page in pages.values where page.runsWhileHidden { page.runsWhileHidden = false }
    }

    func letPagesRunHidden(_ ids: Set<Tab.ID>) {
        for id in ids { pages[id]?.runsWhileHidden = true }
    }

    var awakeCount: Int { pages.count }
    /// Pages that are loaded, not asleep.
    var awakePages: [PageController] { Array(pages.values) }
    func isAwake(_ id: Tab.ID) -> Bool { pages[id] != nil }
}
