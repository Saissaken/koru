import Foundation

/// Private browsing: the window shows a session that is never written to disk. Its tabs, history,
/// cookies and site permissions live in memory and are discarded when you leave. Agents never see it.
public enum PrivateBrowsing {
    /// Commands refused while browsing privately: they would write the private page to the profile
    /// on disk, or swap the profile behind the private session. `adblock.toggleForSite` is the AdBlock
    /// feature's: it would write the private page's site to the profile.
    public static let blockedCommands: Set<CommandID> = [
        .favoritesToggle, .profilesSwitch, .profilesSwitchPosition, .profilesNew, .profilesImport, "adblock.toggleForSite",
        .profilesNext, .profilesPrevious,
    ]

    /// What a refused command says.
    public static let refusal = "Not available in a private window. Close it first (⌘T Close Private Window)."
    /// What `private.close` says when no private window is open.
    public static let notOpen = "No private window is open."

    /// Whether the user may run a command, in private browsing or not.
    public static func allows(_ id: CommandID, isPrivate: Bool) -> Bool {
        isPrivate ? !blockedCommands.contains(id) : id != .privateClose
    }

    /// Whether ⌘T offers a command: the same rule, so New Private Window doesn't show twice.
    public static func offers(_ id: CommandID, isPrivate: Bool) -> Bool {
        allows(id, isPrivate: isPrivate) && !(isPrivate && id == .privateOpen)
    }
}
