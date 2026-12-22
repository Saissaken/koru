import Foundation

// Cookie banners: the CookieBanners feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10).
extension CommandID {
    public static let cookieBannersToggleForSite: CommandID = "cookieBanners.toggleForSite"
    public static let cookieBannersStatus: CommandID = "cookieBanners.status"
}

public enum CookieBannerCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.cookieBannersToggleForSite, title: "Reject or Allow Cookie Banners on This Site",
              summary: "Turns cookie banner rejection off or on for a site. Default: the current site, the opposite of now.",
              keywords: ["cookies", "consent", "gdpr", "banner", "popup", "reject", "broken"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site."),
                          .init("enabled", .boolean, required: false, summary: "Reject cookie banners on it. Default: the opposite of now.")],
              symbol: "hand.raised", availableToAgents: false),
        .init(.cookieBannersStatus, title: "Cookie Banner Status",
              summary: "Whether cookie banners are rejected, on the current site and overall, with recent banners and the skipped sites.",
              keywords: ["cookies", "consent"], symbol: "hand.raised.fill", showsInCommandBar: false),
    ]
}
