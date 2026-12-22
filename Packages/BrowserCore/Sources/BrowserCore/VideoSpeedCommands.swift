import Foundation

// Video speed from the keyboard and ⌘T (`VideoSpeed`).
extension CommandID {
    public static let mediaSpeedUp: CommandID = "media.speedUp"
    public static let mediaSlowDown: CommandID = "media.slowDown"
    public static let mediaResetSpeed: CommandID = "media.resetSpeed"
}

extension CommandCatalog {
    static let videoSpeedCommands: [CommandDescriptor] = [
        .init(.mediaSpeedUp, title: "Speed Up Video",
              summary: "Plays the video you're watching faster, one step at a time up to 3×, and shows the speed for a moment. With no video in front, the tab that played sound last.",
              keywords: ["faster", "playback rate", "speed", "video", "podcast", "1.5x", "2x"],
              symbol: "hare", availableToAgents: false),
        .init(.mediaSlowDown, title: "Slow Down Video",
              summary: "Plays the video you're watching slower, one step at a time down to 0.25×, and shows the speed for a moment.",
              keywords: ["slower", "playback rate", "speed", "video", "0.5x"],
              symbol: "tortoise", availableToAgents: false),
        .init(.mediaResetSpeed, title: "Normal Video Speed",
              summary: "Plays the video you're watching at normal speed (1×) again.",
              keywords: ["reset speed", "normal speed", "1x", "playback rate", "video"],
              symbol: "gauge.with.dots.needle.50percent", availableToAgents: false),
    ]
}
