import Foundation

// Chrome extension commands beyond install, use and remove (those are in BuiltInCommands.swift).
extension CommandID {
    public static let extensionsDeveloperMode: CommandID = "extensions.developerMode"
}

extension CommandCatalog {
    static let extensionCommands: [CommandDescriptor] = [
        .init(.extensionsDeveloperMode, title: "Extension Developer Mode",
              summary: "Lets unsigned extensions in: folders and .zip files. Off by default; Web Store extensions and .crx files need no developer mode.",
              keywords: ["extension", "developer", "unpacked", "folder", "zip", "unsigned", "load"],
              arguments: [.init("on", .boolean, required: false, summary: "true or false; without it, switches.")],
              symbol: "hammer", availableToAgents: false),
    ]
}
