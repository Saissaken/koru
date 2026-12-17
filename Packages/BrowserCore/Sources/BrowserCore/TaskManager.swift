import Foundation

/// The task manager (`tabs.taskManager`): each tab with the memory and processor its web process
/// uses, heaviest first, so you can see which tab slows the Mac down and put it to sleep or close
/// it. The app reads each web process; this works out the rows. See docs/features/task-manager.md.
public struct TaskManager: Sendable {
    /// How often the open window reads the web processes again.
    public static let interval: TimeInterval = 2

    /// What macOS says about one tab's web process. Nil numbers when it doesn't tell.
    public struct Reading: Equatable, Sendable {
        public var process: Int32
        /// Seconds of processor time the process has used since it started.
        public var cpuTime: TimeInterval?
        /// Bytes of memory, as Activity Monitor's Memory column counts them.
        public var memory: UInt64?

        public init(process: Int32, cpuTime: TimeInterval?, memory: UInt64?) {
            self.process = process
            self.cpuTime = cpuTime
            self.memory = memory
        }
    }

    /// A tab to show: asleep tabs have no reading.
    public struct TabLine: Equatable, Sendable {
        public var id: Tab.ID
        public var title: String

        public init(id: Tab.ID, title: String) {
            self.id = id
            self.title = title
        }
    }

    public struct Row: Equatable, Sendable, Identifiable, Encodable {
        public var id: Tab.ID
        public var title: String
        public var isAsleep: Bool
        /// Bytes of memory of the tab's web process. Nil when asleep or unknown.
        public var memoryBytes: UInt64?
        /// Share of one core since the last reading, in percent (100 = one core busy). Nil on the
        /// first reading, when asleep or unknown.
        public var cpuPercent: Double?
        /// How many other tabs share this tab's web process, and so its numbers.
        public var sharedWith: Int

        public init(id: Tab.ID, title: String, isAsleep: Bool, memoryBytes: UInt64?, cpuPercent: Double?, sharedWith: Int) {
            self.id = id
            self.title = title
            self.isAsleep = isAsleep
            self.memoryBytes = memoryBytes
            self.cpuPercent = cpuPercent
            self.sharedWith = sharedWith
        }
    }

    private var last: [Int32: (cpu: TimeInterval, at: Date)] = [:]

    public init() {}

    /// The rows for new readings: awake tabs by memory, heaviest first (processor, then sidebar
    /// order break ties, so rows don't swap between readings), then asleep tabs in sidebar order.
    /// - Parameters:
    ///   - tabs: every tab, in sidebar order.
    ///   - awake: the tabs with a page loaded. An awake tab without a reading shows "—".
    ///   - readings: the awake tabs' web processes, where macOS says.
    public mutating func rows(tabs: [TabLine], awake: Set<Tab.ID>, readings: [Tab.ID: Reading], now: Date) -> [Row] {
        var tabsPerProcess: [Int32: Int] = [:]
        for reading in readings.values { tabsPerProcess[reading.process, default: 0] += 1 }
        var percents: [Int32: Double] = [:]
        var next: [Int32: (cpu: TimeInterval, at: Date)] = [:]
        for reading in readings.values {
            guard let cpu = reading.cpuTime, next[reading.process] == nil else { continue }
            next[reading.process] = (cpu, now)
            // A new process under the same number counts from zero: no share until the next reading.
            if let previous = last[reading.process], cpu >= previous.cpu {
                let elapsed = now.timeIntervalSince(previous.at)
                if elapsed > 0 { percents[reading.process] = (cpu - previous.cpu) / elapsed * 100 }
            }
        }
        last = next
        let rows = tabs.map { tab in
            let reading = readings[tab.id]
            return Row(id: tab.id, title: tab.title, isAsleep: !awake.contains(tab.id), memoryBytes: reading?.memory,
                       cpuPercent: reading.flatMap { percents[$0.process] },
                       sharedWith: reading.map { (tabsPerProcess[$0.process] ?? 1) - 1 } ?? 0)
        }
        let awakeRows = rows.enumerated().filter { !$0.element.isAsleep }.sorted { lhs, rhs in
            let (left, right) = (lhs.element.memoryBytes ?? 0, rhs.element.memoryBytes ?? 0)
            if left != right { return left > right }
            let (leftCPU, rightCPU) = (lhs.element.cpuPercent ?? 0, rhs.element.cpuPercent ?? 0)
            if leftCPU != rightCPU { return leftCPU > rightCPU }
            return lhs.offset < rhs.offset
        }
        return awakeRows.map(\.element) + rows.filter(\.isAsleep)
    }

    /// Memory as people read it: “412 MB”, “1.2 GB”.
    public static func memoryText(_ bytes: UInt64?) -> String {
        guard let bytes else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    /// Processor share as Activity Monitor shows it: “37%”, “0.4%”.
    public static func cpuText(_ percent: Double?) -> String {
        guard let percent else { return "—" }
        return percent < 10 ? String(format: "%.1f%%", percent) : String(format: "%.0f%%", percent)
    }
}
