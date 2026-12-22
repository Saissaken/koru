import Foundation

// Split view, more: a link opened beside the current tab, and synced scrolling
// (`BrowserModel+SplitCommands.swift` runs them).
extension CommandID {
    public static let splitOpenLinkBeside: CommandID = "split.openLinkBeside"
    public static let splitSyncScroll: CommandID = "split.syncScroll"
}

extension CommandCatalog {
    static let splitBesideCommands: [CommandDescriptor] = [
        .init(.splitOpenLinkBeside, title: "Open Link Beside",
              summary: "Opens a web address in a new tab beside the current one, in split view. Or right-click a link › Open Link Beside.",
              keywords: ["split", "side by side", "link", "open beside", "next to"],
              arguments: [.init("url", required: true, summary: "The http or https address to open.")],
              symbol: "rectangle.split.2x1", availableToAgents: false),
        .init(.splitSyncScroll, title: "Sync Scrolling in Split View",
              summary: "Scrolling one tab of the split view on screen scrolls the others to the same place, by how far down the page it is. Run it again to stop.",
              keywords: ["split", "scroll", "together", "sync", "compare", "lock"],
              arguments: [.init("on", .boolean, required: false, summary: "true syncs, false stops; without it, switches.")],
              symbol: "arrow.up.and.down.square", availableToAgents: false),
    ]
}
