import Foundation

// Sites, and apps, whose links always open in one profile (`SiteProfileRules`).
extension CommandID {
    public static let sitesSetProfile: CommandID = "sites.setProfile"
    public static let sitesClearProfile: CommandID = "sites.clearProfile"
    public static let sitesList: CommandID = "sites.list"
    public static let sitesSetProfileForApp: CommandID = "sites.setProfileForApp"
    public static let sitesClearProfileForApp: CommandID = "sites.clearProfileForApp"
}

extension CommandCatalog {
    static let siteRuleCommands: [CommandDescriptor] = [
        .init(.sitesSetProfile, title: "Always Open Site in Profile",
              summary: "Makes a site, and its subdomains, always open in a profile, from links, typed addresses and other apps. Default: the current site.",
              keywords: ["always open", "rule", "route", "work", "personal", "site", "domain"],
              arguments: [.init("profile", summary: "The profile id or name."),
                          .init("site", required: false, summary: "A site like example.com. Default: the current page's site.")],
              symbol: "arrow.triangle.turn.up.right.diamond", availableToAgents: false),
        .init(.sitesClearProfile, title: "Stop Always Opening Site in Profile",
              summary: "Removes a site's profile rule, so it opens wherever you are. Default: the current site.",
              keywords: ["always open", "rule", "remove", "forget"],
              arguments: [.init("site", required: false, summary: "A site like example.com. Default: the current page's site.")],
              symbol: "arrow.uturn.left.circle", availableToAgents: false),
        .init(.sitesSetProfileForApp, title: "Always Open Links from App in Profile",
              summary: "Makes links another app hands over, like Slack or Messages, always open in a profile. A site's own rule wins. Default: the app that sent the last link.",
              keywords: ["air traffic control", "app", "rule", "route", "slack", "mail", "messages", "work", "personal"],
              arguments: [.init("profile", summary: "The profile id or name."),
                          .init("app", required: false, summary: "The app's name or bundle id, like Slack or com.tinyspeck.slackmacgap. Default: the app that sent the last link.")],
              symbol: "app.connected.to.app.below.fill", availableToAgents: false),
        .init(.sitesClearProfileForApp, title: "Stop Always Opening Links from App in Profile",
              summary: "Removes an app's profile rule, so its links open wherever you are.",
              keywords: ["air traffic control", "app", "rule", "remove", "forget"],
              arguments: [.init("app", summary: "The app's name or bundle id.")],
              symbol: "arrow.uturn.left.circle", availableToAgents: false),
        .init(.sitesList, title: "List Site Rules", summary: "Lists the sites, and the apps, whose links always open in a profile, with the profile's id and name.",
              symbol: "list.bullet.indent", showsInCommandBar: false),
    ]
}
