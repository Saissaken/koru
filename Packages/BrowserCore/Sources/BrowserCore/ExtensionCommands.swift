import Foundation

// Chrome extension commands beyond install, use and remove (those are in BuiltInCommands.swift).
extension CommandID {
    public static let extensionsDeveloperMode: CommandID = "extensions.developerMode"
    public static let extensionsCommand: CommandID = "extensions.command"
    public static let extensionsSiteAccess: CommandID = "extensions.siteAccess"
    public static let extensionsCheckUpdates: CommandID = "extensions.checkUpdates"
}

extension CommandCatalog {
    static let extensionCommands: [CommandDescriptor] = [
        .init(.extensionsDeveloperMode, title: "Extension Developer Mode",
              summary: "Lets unsigned extensions in: folders and .zip files. Off by default; Web Store extensions and .crx files need no developer mode.",
              keywords: ["extension", "developer", "unpacked", "folder", "zip", "unsigned", "load"],
              arguments: [.init("on", .boolean, required: false, summary: "true or false; without it, switches.")],
              symbol: "hammer", availableToAgents: false),
        .init(.extensionsCommand, title: "Extension Shortcut",
              summary: "Runs one of an extension's own commands, the ones its manifest gives a keyboard shortcut, on the current page.",
              keywords: ["extension", "shortcut", "keyboard", "command", "hotkey"],
              arguments: [.init("command", summary: "The extension's id or name, a slash and the command's name, like vimium/_execute_action.")],
              symbol: "keyboard", availableToAgents: false),
        .init(.extensionsSiteAccess, title: "Extension Site Access",
              summary: "Chooses which sites an extension may read and change: every site it asks for, only a site you use it on (for an hour), or only the sites you list.",
              keywords: ["extension", "site access", "permissions", "on click", "sites", "hosts", "privacy"],
              arguments: [.init("extension", summary: "The extension id or name."),
                          .init("access", required: false, summary: "all, click or sites. Without it: on click if it runs on all sites, else all sites."),
                          .init("sites", required: false, summary: "With sites: links or host names, separated by commas.")],
              symbol: "lock.shield", availableToAgents: false),
        .init(.extensionsCheckUpdates, title: "Check for Extension Updates",
              summary: "Asks the Chrome Web Store for newer versions of the extensions installed from it and installs them, keeping their data and what you allowed. Koru also checks once a day.",
              keywords: ["extension", "update", "upgrade", "web store", "new version"],
              symbol: "arrow.triangle.2.circlepath", availableToAgents: false),
    ]
}
