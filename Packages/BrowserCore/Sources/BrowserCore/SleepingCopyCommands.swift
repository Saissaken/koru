import Foundation

// The static copy a sleeping tab shows when you open it (`SleepingCopy`).
extension CommandID {
    public static let tabsShowLivePage: CommandID = "tabs.showLivePage"
}

extension CommandCatalog {
    static let sleepingCopyCommands: [CommandDescriptor] = [
        .init(.tabsShowLivePage, title: "Show Live Page",
              summary: "A tab that slept shows a static copy of its page while it reloads. This shows the live page now, like a click or a key.",
              keywords: ["wake", "sleeping", "copy", "snapshot", "hibernate", "reload"],
              symbol: "sun.max", availableToAgents: false),
    ]
}
