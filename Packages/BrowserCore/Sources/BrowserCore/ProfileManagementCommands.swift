import Foundation

// Renaming a profile, changing its icon and deleting it: Settings › Profiles and ⌘T run these, never the profile list directly.
extension CommandID {
    public static let profilesRename: CommandID = "profiles.rename"
    public static let profilesDelete: CommandID = "profiles.delete"
    public static let profilesSetSymbol: CommandID = "profiles.setSymbol"
}

extension CommandCatalog {
    static let profileManagementCommands: [CommandDescriptor] = [
        .init(.profilesRename, title: "Rename Profile…",
              summary: "Gives a profile a new name. Without a name, asks for one. Default: the active profile.",
              keywords: ["name", "title", "edit", "space"],
              arguments: [.init("name", required: false, summary: "The new name."),
                          .init("profile", required: false, summary: "The profile id or name. Default: the active one.")],
              symbol: "pencil", availableToAgents: false),
        .init(.profilesDelete, title: "Delete Profile…",
              summary: "Deletes a profile with its tabs, sign-ins, cookies and website data. The menu, ⌘T and Settings ask first. The last profile can't be deleted.",
              keywords: ["remove", "erase", "space"],
              arguments: [.init("profile", summary: "The profile id or name.")],
              symbol: "trash", availableToAgents: false, isDestructive: true),
        .init(.profilesSetSymbol, title: "Profile Icon",
              summary: "Changes the icon a profile shows in the sidebar. Default: the active profile.",
              keywords: ["icon", "symbol", "picture", "image", "space"],
              arguments: [.init("symbol", summary: "One of: " + Profile.symbols.joined(separator: ", ") + "."),
                          .init("profile", required: false, summary: "The profile id or name. Default: the active one.")],
              symbol: "person.crop.circle", availableToAgents: false),
    ]
}
