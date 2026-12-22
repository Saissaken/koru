import Foundation

// Hide an element: the HideElements feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let pageHideElement: CommandID = "page.hideElement"
    public static let siteHiddenElements: CommandID = "site.hiddenElements"
    public static let siteUnhideAll: CommandID = "site.unhideAll"
}

public enum HideElementCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.pageHideElement, title: "Hide an Element…",
              summary: "Hides a banner, popup or box on the current site, from now on. Without a selector, lets you click it on the page: ↑ picks the box around it, Esc cancels.",
              keywords: ["hide", "remove", "element", "banner", "popup", "pop-up", "overlay", "annoyance", "zap", "block", "box", "newsletter"],
              arguments: [.init("selector", required: false, summary: "A CSS selector to hide. Default: click the element on the page.")],
              symbol: "eye.slash", availableToAgents: false),
        .init(.siteHiddenElements, title: "Hidden Elements on This Site",
              summary: "The CSS selectors hidden on a site with Hide an Element, oldest first. Default: the current site.",
              keywords: ["hide", "hidden", "elements"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site.")],
              symbol: "eye.slash", showsInCommandBar: false),
        .init(.siteUnhideAll, title: "Show Hidden Elements",
              summary: "Shows everything hidden on a site with Hide an Element again. Default: the current site.",
              keywords: ["unhide", "show", "hidden", "elements", "undo", "restore", "reset"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site.")],
              symbol: "eye", availableToAgents: false),
    ]
}
