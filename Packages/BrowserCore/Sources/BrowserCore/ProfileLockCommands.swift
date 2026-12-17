import Foundation

// Locking a profile or private windows with Touch ID (`ProfileLock`).
extension CommandID {
    public static let profilesLock: CommandID = "profiles.lock"
    public static let profilesUnlock: CommandID = "profiles.unlock"
    public static let profilesSetLock: CommandID = "profiles.setLock"
    public static let settingsLockPrivateWindows: CommandID = "settings.lockPrivateWindows"
    public static let settingsLockAfter: CommandID = "settings.lockAfter"
}

extension CommandCatalog {
    static let profileLockCommands: [CommandDescriptor] = [
        .init(.profilesLock, title: "Lock Profile Now",
              summary: "Covers the window until you unlock it with Touch ID or your Mac's password: the active profile, or the private window.",
              keywords: ["lock", "touch id", "hide", "privacy", "cover", "password"],
              symbol: "lock", availableToAgents: false),
        .init(.profilesUnlock, title: "Unlock Profile",
              summary: "Asks for Touch ID or your Mac's password and uncovers the window.",
              keywords: ["unlock", "touch id", "password"], symbol: "lock.open", availableToAgents: false),
        .init(.profilesSetLock, title: "Lock Profile with Touch ID",
              summary: "Whether a profile locks by itself when you come back after a while away, and at launch. Default: the active profile, toggled.",
              keywords: ["lock", "touch id", "privacy", "auto lock"],
              arguments: [.init("profile", required: false, summary: "The profile id or name. Default: the active one."),
                          .init("enabled", .boolean, required: false, summary: "On or off. Default: the opposite of now.")],
              symbol: "lock.rectangle", availableToAgents: false),
        .init(.settingsLockPrivateWindows, title: "Lock Private Windows with Touch ID",
              summary: "Whether private windows lock by themselves when you come back after a while away.",
              keywords: ["lock", "touch id", "private", "incognito"],
              arguments: [.init("enabled", .boolean, required: false, summary: "On or off. Default: the opposite of now.")],
              symbol: "lock.rectangle", availableToAgents: false),
        .init(.settingsLockAfter, title: "Lock After",
              summary: "How long Koru or the Mac is away before a locked profile or private window covers itself: 1, 5, 15 or 60 minutes.",
              keywords: ["lock", "touch id", "minutes", "away", "timeout"],
              arguments: [.init("minutes", .integer, summary: "1, 5, 15 or 60.")],
              symbol: "timer", availableToAgents: false),
    ]
}
