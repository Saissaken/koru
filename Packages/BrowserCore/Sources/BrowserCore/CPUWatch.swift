import Foundation

/// Finds background tabs that keep the processor busy, like a page stuck in a loop or mining:
/// after `noticeAfter` of it a notice names the tab, and if it keeps on for `sleepAfter` more,
/// the tab goes to sleep. Opening the tab, or the tab calming down, starts over.
/// See docs/features/cpu-hungry-tabs.md.
public struct CPUWatch: Sendable {
    /// How often the app reads each background tab's processor time.
    public static let interval: TimeInterval = 15
    /// Share of one core, between two readings, from which a tab counts as burning.
    public static let busyShare = 0.5
    /// How long a tab burns before the notice.
    public static let noticeAfter: TimeInterval = 30
    /// How long after the notice a tab that still burns goes to sleep.
    public static let sleepAfter: TimeInterval = 120

    public enum Action: Equatable, Sendable {
        case notice(Tab.ID)
        case sleep(Tab.ID)
    }

    private struct Track: Sendable {
        var cpu: TimeInterval
        var at: Date
        var burningSince: Date?
        var noticedAt: Date?
        /// Busy with something you'd notice (media, the camera, typed text): left alone until it calms down.
        var spared = false
    }

    private var tracks: [Tab.ID: Track] = [:]

    public init() {}

    /// Takes new readings and says what to do.
    /// - Parameter readings: the processor time (seconds) each tab that may sleep has used so far:
    ///   awake, off screen, with a web process of its own. A tab missing from them starts over.
    /// - Returns: notices and sleeps, in no particular order.
    public mutating func update(_ readings: [Tab.ID: TimeInterval], now: Date) -> [Action] {
        tracks = tracks.filter { readings[$0.key] != nil }
        var actions: [Action] = []
        for (id, cpu) in readings {
            guard var track = tracks[id] else {
                tracks[id] = Track(cpu: cpu, at: now)
                continue
            }
            let elapsed = now.timeIntervalSince(track.at)
            guard elapsed > 0 else { continue }
            // A new web process (a reload, or the page moved to another site) counts from zero.
            let burning = cpu >= track.cpu && (cpu - track.cpu) / elapsed >= Self.busyShare
            if burning {
                track.burningSince = track.burningSince ?? track.at
            } else {
                track.burningSince = nil
                track.noticedAt = nil
                track.spared = false
            }
            track.cpu = cpu
            track.at = now
            if let since = track.burningSince, !track.spared {
                if let noticed = track.noticedAt {
                    if now.timeIntervalSince(noticed) >= Self.sleepAfter {
                        actions.append(.sleep(id))
                        tracks[id] = nil
                        continue
                    }
                } else if now.timeIntervalSince(since) >= Self.noticeAfter {
                    track.noticedAt = now
                    actions.append(.notice(id))
                }
            }
            tracks[id] = track
        }
        return actions
    }

    /// The tab is busy with something you'd notice going to sleep: no notice and no sleep until it
    /// stops burning.
    public mutating func spare(_ id: Tab.ID) {
        tracks[id]?.spared = true
        tracks[id]?.noticedAt = nil
    }

    /// Tabs whose web process serves only them, from each awake tab's process: CPU of a process
    /// several tabs share can't be told apart, so those tabs are never blamed.
    public static func ownProcesses<P: Hashable>(_ processes: [Tab.ID: P]) -> Set<Tab.ID> {
        var counts: [P: Int] = [:]
        for process in processes.values { counts[process, default: 0] += 1 }
        return Set(processes.filter { counts[$0.value] == 1 }.keys)
    }
}
