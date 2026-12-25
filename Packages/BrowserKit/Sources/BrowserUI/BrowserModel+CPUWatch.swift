import BrowserCore
import Foundation
import WebEngine

/// A background tab that burns CPU gets a notice, and sleeps 2 minutes later if it keeps on.
/// The rules are BrowserCore's `CPUWatch`; see docs/features/cpu-hungry-tabs.md.
extension BrowserModel {
    /// Reads background tabs' processor time every 15 seconds. The tolerance lets macOS group the
    /// wakeup with others to save battery.
    func startCPUWatch() -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(CPUWatch.interval), tolerance: .seconds(3))
                await self?.watchCPU()
            }
        }
    }

    /// One round: reads, then shows notices and puts tabs to sleep. Off with hibernation.
    public func watchCPU(now: Date = Date()) async {
        guard settings.hibernateAfterMinutes > 0 else {
            cpuWatch = CPUWatch()
            return
        }
        await act(on: cpuWatch.update(cpuReadings(), now: now))
    }

    /// The processor time (seconds) of each tab that may be blamed: awake, off screen, not an
    /// agent's, with a web process of its own. Empty when macOS doesn't tell.
    func cpuReadings() -> [Tab.ID: TimeInterval] {
        var processes: [Tab.ID: pid_t] = [:]
        var mayBlame: Set<Tab.ID> = []
        let shown = session
        // Agents' pages run in the background on purpose, like the tabs shared with them.
        let agents = self.agents.activity.tabs.union(self.agents.activity.focusedTabs).union(self.agents.activity.sharedTabs)
        for live in liveSessions {
            let onScreen = live === shown ? Set(live.tabs.visibleIDs) : []
            for id in live.awakeIDs {
                guard let pid = live.awakePage(id)?.webProcessID else { continue }
                processes[id] = pid
                if !onScreen.contains(id) && !agents.contains(id) { mayBlame.insert(id) }
            }
        }
        var readings: [Tab.ID: TimeInterval] = [:]
        for id in CPUWatch.ownProcesses(processes).intersection(mayBlame) {
            if let pid = processes[id], let time = PageController.processorTime(of: pid) { readings[id] = time }
        }
        return readings
    }

    /// Shows the notices and puts the tabs to sleep, sparing tabs busy with something you'd notice.
    func act(on actions: [CPUWatch.Action]) async {
        for action in actions {
            switch action {
            case .notice(let id):
                guard case let (live, page)? = awake(id), let tab = live.tabs.tab(id) else { continue }
                if await page.isBusy() {
                    cpuWatch.spare(id)
                } else {
                    let name = tab.displayTitle(live: page.state.title)
                    showToast(String(localized: "“\(name)” is using a lot of energy in the background. It goes to sleep in 2 minutes unless you open it."),
                              symbol: "bolt.fill")
                }
            case .sleep(let id):
                guard case let (live, page)? = awake(id), let tab = live.tabs.tab(id) else { continue }
                guard !(await page.isBusy()) else { continue }
                let name = tab.displayTitle(live: page.state.title)
                // Another profile's selected tab isn't on screen, so it may sleep, as with hibernation.
                if await live.sleep([id], sparingOnScreen: live === session) == 1 {
                    showToast(String(localized: "“\(name)” went to sleep: it was using a lot of energy. It reloads when you open it."),
                              symbol: "moon.zzz")
                }
            }
        }
    }

    private func awake(_ id: Tab.ID) -> (ProfileSession, PageController)? {
        for live in liveSessions {
            if let page = live.awakePage(id) { return (live, page) }
        }
        return nil
    }
}
