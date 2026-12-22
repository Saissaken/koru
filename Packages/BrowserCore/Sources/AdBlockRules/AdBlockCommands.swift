import BrowserCore
import Foundation

// The ad blocker's commands. The AdBlock feature declares them (`BrowserFeature.commands`), so
// they're in the catalog, ⌘T and MCP only while the feature is in the app.
extension CommandID {
    public static let adblockToggleForSite: CommandID = "adblock.toggleForSite"
    public static let adblockStatus: CommandID = "adblock.status"
}

public enum AdBlockCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.adblockToggleForSite, title: "Block or Allow Ads on This Site", summary: "Turns ad blocking off or on for a site. Default: the current site, the opposite of now.",
              keywords: ["adblock", "ads", "trackers", "allow", "whitelist", "broken"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site."),
                          .init("enabled", .boolean, required: false, summary: "Block ads on it. Default: the opposite of now.")],
              symbol: "shield.lefthalf.filled", availableToAgents: false),
        .init(.adblockStatus, title: "Ad Blocker Status", summary: "Whether ads are blocked, on the current site and overall, about how many were blocked on this page, the lists and the allowed sites.",
              keywords: ["adblock", "ads"], symbol: "shield", showsInCommandBar: false),
    ]
}
