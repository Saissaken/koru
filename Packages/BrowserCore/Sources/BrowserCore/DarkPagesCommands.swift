import Foundation

// Dark pages: the DarkPages feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let darkPagesToggleForSite: CommandID = "darkPages.toggleForSite"
    public static let darkPagesResetSite: CommandID = "darkPages.resetSite"
    public static let darkPagesAuto: CommandID = "darkPages.auto"
    public static let darkPagesStatus: CommandID = "darkPages.status"
}

public enum DarkPagesCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.darkPagesToggleForSite, title: "Dark Mode for This Site",
              summary: "Draws a site dark, or as it is, from now on, whatever the automatic setting says. Default: the current site, the opposite of what it shows now.",
              keywords: ["dark", "night", "invert", "theme", "light", "dark reader"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site."),
                          .init("enabled", .boolean, required: false, summary: "Draw it dark. Default: the opposite of what it shows now.")],
              symbol: "circle.lefthalf.filled"),
        .init(.darkPagesResetSite, title: "Use Automatic Dark Mode on This Site",
              summary: "Forgets the choice made for a site, so the automatic setting decides again. Default: the current site.",
              keywords: ["dark", "night", "reset", "forget", "automatic"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site.")],
              symbol: "arrow.uturn.backward.circle"),
        .init(.darkPagesAuto, title: "Automatically Darken Light Pages",
              summary: "While your Mac is in Dark Mode, draws dark every page whose background is light. Sites with a choice of their own keep it.",
              keywords: ["dark", "night", "automatic", "auto", "theme"],
              arguments: [.init("enabled", .boolean, required: false, summary: "Darken light pages by themselves. Default: the opposite of now.")],
              symbol: "moon"),
        .init(.darkPagesStatus, title: "Dark Pages Status",
              summary: "Whether the current page is drawn dark and why, the automatic setting and every site with a choice, as JSON.",
              keywords: ["dark"], symbol: "moon.circle", showsInCommandBar: false),
    ]
}
