import AdBlockRules
import BrowserCore

extension CommandCatalog {
    /// The built-in commands and those features declare (`BrowserFeature.commands`), in the core or
    /// in a Foundation-only target like the ad blocker's: every command the app has, for tests that
    /// check them all.
    static let everyCommand: [CommandDescriptor] = builtIn + AdBlockCommands.descriptors + DarkPagesCommands.descriptors
        + ReaderCommands.descriptors + ExtensionCommands.descriptors + CookieBannerCommands.descriptors
        + PageAssistantCommands.descriptors + WebRTCCommands.descriptors + HideElementCommands.descriptors
        + LinkHintCommands.descriptors + ViewerCommands.descriptors
}
