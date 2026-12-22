import AdBlockRules
import BrowserCore

extension CommandCatalog {
    /// The built-in commands and those features declare in a Foundation-only target, like the ad
    /// blocker's: every command the app has, for tests that check them all.
    static let everyCommand: [CommandDescriptor] = builtIn + AdBlockCommands.descriptors
}
