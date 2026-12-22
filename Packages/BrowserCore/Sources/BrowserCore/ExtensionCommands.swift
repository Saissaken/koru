import Foundation

// Chrome extension commands beyond install, use and remove (those are in BuiltInCommands.swift).
extension CommandID {
    public static let extensionsDeveloperMode: CommandID = "extensions.developerMode"
    public static let extensionsCommand: CommandID = "extensions.command"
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
    ]
}
