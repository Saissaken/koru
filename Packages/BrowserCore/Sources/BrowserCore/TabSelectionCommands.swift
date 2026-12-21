import Foundation

// Several tabs at once (`TabSelection`), and one tab to another profile.
extension CommandID {
    public static let tabsCloseSelected: CommandID = "tabs.closeSelected"
    public static let tabsMoveSelected: CommandID = "tabs.moveSelected"
    public static let tabsMoveToProfile: CommandID = "tabs.moveToProfile"
}

extension CommandCatalog {
    static let tabSelectionCommands: [CommandDescriptor] = [
        .init(.tabsCloseSelected, title: "Close Selected Tabs",
              summary: "Closes the tabs picked with ⌘-click or ⇧-click in the sidebar; ⌘Z brings them back.",
              keywords: ["close", "several", "multiple", "selected", "picked"], symbol: "xmark.square", showsInCommandBar: false,
              availableToAgents: false, isDestructive: true),
        .init(.tabsMoveSelected, title: "Move Selected Tabs",
              summary: "Moves the tabs picked in the sidebar to a folder, made if it doesn't exist, or to another profile, where they open again.",
              keywords: ["move", "several", "multiple", "selected", "folder", "profile"],
              arguments: [.init("folder", required: false, summary: "The folder's name; empty: out of folders."),
                          .init("profile", required: false, summary: "Another profile, by id or name.")],
              symbol: "folder", showsInCommandBar: false, availableToAgents: false),
        .init(.tabsMoveToProfile, title: "Move Tab to Profile",
              summary: "Opens a tab again in another profile, with that profile's sign-ins, and closes it here. In the sidebar, drag the tab onto the profile's icon.",
              keywords: ["move", "profile", "send", "sign in", "account"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab."),
                          .init("profile", summary: "Another profile, by id or name.")],
              symbol: "person.crop.circle", showsInCommandBar: false, availableToAgents: false),
    ]
}
