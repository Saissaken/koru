import Foundation

// Tabs as links to take elsewhere (`TabLinks.swift`): Markdown, or link files in a Finder folder.
extension CommandID {
    public static let tabsCopyAsMarkdown: CommandID = "tabs.copyAsMarkdown"
    public static let tabsSaveToFolder: CommandID = "tabs.saveToFolder"
}

extension CommandCatalog {
    static let tabLinkCommands: [CommandDescriptor] = [
        .init(.tabsCopyAsMarkdown, title: "Copy Tabs as Markdown Links",
              summary: "Copies the tabs picked with ⌘-click or ⇧-click in the sidebar, or one tab, as Markdown links: [Title](address), one per line.",
              keywords: ["markdown", "links", "copy", "share", "notes", "list", "selected", "several"],
              arguments: [.init("id", required: false, summary: "The tab id when none are picked. Default: the current tab.")],
              symbol: "text.badge.plus", availableToAgents: false),
        .init(.tabsSaveToFolder, title: "Save Tabs to Folder",
              summary: "Saves the tabs picked in the sidebar, or one tab, as link files in a Finder folder you choose. Double-click one to open its page.",
              keywords: ["save", "folder", "finder", "webloc", "links", "export", "selected", "several"],
              arguments: [.init("id", required: false, summary: "The tab id when none are picked. Default: the current tab.")],
              symbol: "folder.badge.plus", availableToAgents: false),
    ]
}
