import BrowserCore

// Commands of features that the window runs by name, like the ad blocker's in Site Info. Their
// feature declares them (`BrowserFeature.commands`); without it they answer "unknown command".
extension CommandID {
    static let adblockToggleForSite: CommandID = "adblock.toggleForSite"
    static let adblockStatus: CommandID = "adblock.status"
}
