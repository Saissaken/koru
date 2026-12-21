import Foundation

// Live folders: sidebar folders that fill themselves from GitHub or a feed (`LiveFolders.swift`).
extension CommandID {
    public static let foldersCreateLive: CommandID = "folders.createLive"
    public static let foldersRefresh: CommandID = "folders.refresh"
}

extension CommandCatalog {
    static let liveFolderCommands: [CommandDescriptor] = [
        .init(.foldersCreateLive, title: "New Live Folder",
              summary: "Adds a sidebar folder that fills itself from GitHub (your pull requests, review requests or issues) or an RSS or Atom feed, and checks again every 30 minutes. New items get a dot. Without a source, asks for one.",
              keywords: ["folder", "live", "feed", "rss", "atom", "github", "pull requests", "issues", "reviews", "subscribe"],
              arguments: [.init("github", required: false, summary: "A GitHub login. Koru uses GitHub's public search, without a token."),
                          .init("list", required: false, summary: "With github: \"pullRequests\" (default), \"reviewRequests\" or \"issues\"."),
                          .init("feed", required: false, summary: "An RSS or Atom feed's address, instead of github."),
                          .init("name", required: false, summary: "The folder's name. Default: from the source.")],
              symbol: "antenna.radiowaves.left.and.right", availableToAgents: false),
        .init(.foldersRefresh, title: "Check Live Folders Now",
              summary: "Checks live folders now instead of waiting for the next 30-minute check.",
              keywords: ["folder", "live", "feed", "update", "refresh", "check"],
              arguments: [.init("name", required: false, summary: "One live folder. Default: all of them.")],
              symbol: "arrow.clockwise", availableToAgents: false),
    ]
}
