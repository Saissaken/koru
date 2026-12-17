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
        var pages: [Tab.ID: (session: ProfileSession, page: PageController)] = [:]
        var mayBlame: Set<Tab.ID> = []
        let shown = session
        // Agents' pages run in the background on purpose, like the tabs shared with them.
        let agents = agent.tabs.union(agent.focusedTabs).union(agent.sharedTabs)
        for live in liveSessions {
            let onScreen = live === shown ? Set(live.tabs.visibleIDs) : []
            for id in live.awakeIDs {
                guard let page = live.awakePage(id) else { continue }
                pages[id] = (live, page)
                if !onScreen.contains(id) && !agents.contains(id) { mayBlame.insert(id) }
            }
        }
        let processes = pages.compactMapValues { $0.page.webProcessID }
        var readings: [Tab.ID: TimeInterval] = [:]
        for id in CPUWatch.ownProcesses(processes).intersection(mayBlame) {
            if let pid = processes[id], let time = PageController.processorTime(of: pid) { readings[id] = time }
        }
        for action in cpuWatch.update(readings, now: now) {
            switch action {
            case .notice(let id):
                guard let entry = pages[id], let tab = entry.session.tabs.tab(id) else { continue }
                if await entry.page.isBusy() {
                    cpuWatch.spare(id)
                } else {
                    showToast(String(localized: "“\(tab.displayTitle)” is using a lot of energy in the background. It goes to sleep in 2 minutes unless you open it."),
                              symbol: "bolt.fill")
                }
            case .sleep(let id):
                guard let entry = pages[id], let tab = entry.session.tabs.tab(id) else { continue }
                guard !(await entry.page.isBusy()) else { continue }
                // Another profile's selected tab isn't on screen, so it may sleep, as with hibernation.
                if await entry.session.sleep([id], sparingOnScreen: entry.session === session) == 1 {
                    showToast(String(localized: "“\(tab.displayTitle)” went to sleep: it was using a lot of energy. It reloads when you open it."),
                              symbol: "moon.zzz")
                }
            }
        }
    }
}
