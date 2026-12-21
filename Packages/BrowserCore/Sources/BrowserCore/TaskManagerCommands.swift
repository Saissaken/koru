import Foundation

// The task manager: which tab uses the most memory and processor (`TaskManager`).
extension CommandID {
    public static let tabsTaskManager: CommandID = "tabs.taskManager"
}

extension CommandCatalog {
    static let taskManagerCommands: [CommandDescriptor] = [
        .init(.tabsTaskManager, title: "Task Manager",
              summary: "Every tab with the memory and processor it uses, heaviest first, to put the heavy ones to sleep or close them. Agents get their own tabs.",
              keywords: ["memory", "cpu", "processor", "energy", "slow", "heavy", "activity monitor", "performance", "ram"],
              symbol: "gauge.with.dots.needle.67percent"),
    ]
}
