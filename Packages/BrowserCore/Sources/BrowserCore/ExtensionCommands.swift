import Foundation

// Chrome extensions: the Extensions feature declares these (`BrowserFeature.commands`), so they're in
// the catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let extensionsList: CommandID = "extensions.list"
    public static let extensionsInstall: CommandID = "extensions.install"
    public static let extensionsRemove: CommandID = "extensions.remove"
    public static let extensionsToggle: CommandID = "extensions.toggle"
    public static let extensionsUse: CommandID = "extensions.use"
    public static let extensionsOptions: CommandID = "extensions.options"
    public static let extensionsDeveloperMode: CommandID = "extensions.developerMode"
    public static let extensionsCommand: CommandID = "extensions.command"
    public static let extensionsSiteAccess: CommandID = "extensions.siteAccess"
    public static let extensionsCheckUpdates: CommandID = "extensions.checkUpdates"
}

public enum ExtensionCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.extensionsList, title: "List Extensions", summary: "Lists installed Chrome extensions with their ids, versions, whether each is on and what it can reach.",
              keywords: ["extensions", "add-ons", "plugins"], symbol: "puzzlepiece", showsInCommandBar: false),
        .init(.extensionsInstall, title: "Install Extension…",
              summary: "Installs a Chrome extension from a Chrome Web Store link or id, a folder, a .zip or a .crx. Without a source: the Web Store page you're on, or a file picker.",
              keywords: ["extension", "add-on", "plugin", "chrome web store", "crx", "add"],
              arguments: [.init("source", required: false, summary: "A Chrome Web Store link or id, or the path of a folder, .zip or .crx.")],
              symbol: "puzzlepiece.extension", availableToAgents: false),
        .init(.extensionsRemove, title: "Remove Extension", summary: "Uninstalls an extension and deletes its data in every profile.",
              keywords: ["extension", "uninstall", "delete"], arguments: [.init("extension", summary: "The extension id or name.")],
              symbol: "trash", availableToAgents: false),
        .init(.extensionsToggle, title: "Turn Extension On or Off", summary: "Turns an installed extension on or off without removing it.",
              keywords: ["extension", "enable", "disable"],
              arguments: [.init("extension", summary: "The extension id or name."),
                          .init("enabled", .boolean, required: false, summary: "On or off. Default: the opposite of now.")],
              symbol: "puzzlepiece", availableToAgents: false),
        .init(.extensionsUse, title: "Use Extension", summary: "Opens an extension's popup for the current page, like clicking its toolbar button in Chrome.",
              keywords: ["extension", "popup", "toolbar", "button", "action"],
              arguments: [.init("extension", summary: "The extension id or name.")],
              symbol: "puzzlepiece.extension.fill", availableToAgents: false),
        .init(.extensionsOptions, title: "Extension Settings", summary: "Opens an extension's own settings page in a new tab.",
              keywords: ["extension", "options", "preferences", "configure"],
              arguments: [.init("extension", summary: "The extension id or name.")],
              symbol: "gearshape.2", availableToAgents: false),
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
