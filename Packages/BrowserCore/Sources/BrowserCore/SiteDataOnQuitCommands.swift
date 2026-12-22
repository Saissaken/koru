import Foundation

// Clear site data when Koru quits, except kept sites (`SiteDataOnQuit.swift`).
extension CommandID {
    public static let privacyClearOnQuit: CommandID = "privacy.clearOnQuit"
    public static let privacyKeepSite: CommandID = "privacy.keepSite"
}

extension CommandCatalog {
    static let siteDataOnQuitCommands: [CommandDescriptor] = [
        .init(.privacyClearOnQuit, title: "Clear Website Data When Koru Quits",
              summary: "Each time Koru quits, forgets the cookies and website data of every profile and container, except the sites you keep. Default: the opposite of now.",
              keywords: ["cookies", "quit", "exit", "forget", "privacy", "sign out", "storage", "erase"],
              arguments: [.init("enabled", .boolean, required: false, summary: "Clear when quitting. Default: the opposite of now.")],
              symbol: "trash.circle", availableToAgents: false),
        .init(.privacyKeepSite, title: "Keep This Site's Data When Koru Quits",
              summary: "Keeps a site's cookies and website data, so you stay signed in, when Koru clears data on quit. Default: the current site, the opposite of now.",
              keywords: ["cookies", "quit", "keep", "allow", "signed in", "exception", "privacy"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site."),
                          .init("keep", .boolean, required: false, summary: "Keep its data. Default: the opposite of now.")],
              symbol: "checkmark.shield", availableToAgents: false),
    ]
}
