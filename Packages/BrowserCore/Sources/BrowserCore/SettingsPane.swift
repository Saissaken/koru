import Foundation

/// One page of the Settings window, listed in its sidebar like System Settings.
public enum SettingsPane: String, CaseIterable, Identifiable, Sendable {
    case general
    case appearance
    case shortcuts
    case profiles
    case websites
    case privacy
    case performance
    case features
    case extensions
    case agents
    case updates

    public var id: String { rawValue }

    /// SF Symbol drawn white on the pane's colored square.
    public var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "circle.lefthalf.filled"
        case .shortcuts: "keyboard.fill"
        case .profiles: "person.2.fill"
        case .websites: "hand.raised.fill"
        case .privacy: "lock.shield.fill"
        case .performance: "gauge.with.dots.needle.67percent"
        case .features: "switch.2"
        case .extensions: "puzzlepiece.extension.fill"
        case .agents: "sparkles"
        case .updates: "arrow.down.circle.fill"
        }
    }

    /// The square's color, as a name the UI maps to a system color.
    public var tint: String {
        switch self {
        case .general: "gray"
        case .appearance: "indigo"
        case .shortcuts: "pink"
        case .profiles: "blue"
        case .websites: "red"
        case .privacy: "cyan"
        case .performance: "green"
        case .features: "orange"
        case .extensions: "mint"
        case .agents: "purple"
        case .updates: "teal"
        }
    }

    /// Words that find the pane from the Settings search field, besides its title.
    public var keywords: [String] {
        switch self {
        case .general: ["search engine", "google", "duckduckgo", "quit", "swipe", "gesture", "trackpad", "meaning", "semantic", "related", "user agent", "browser identity", "safari", "chrome", "firefox", "compatibility", "downloads", "download folder", "save", "reset", "factory", "erase", "start over"]
        case .appearance: ["sidebar", "left", "right", "layout"]
        case .shortcuts: ["keyboard", "keys", "hotkeys", "bindings", "command", "customize"]
        case .profiles: ["profile", "work", "personal", "accounts", "sign-ins", "cookies", "sites", "always open", "rules"]
        case .websites: ["permissions", "camera", "microphone", "location", "notifications", "screen sharing", "pop-ups", "autoplay", "javascript", "clean links", "privacy", "sites", "cookies", "website data", "clear", "cache"]
        case .privacy: ["crash", "reports", "diagnostics", "hang", "freeze", "bug", "share"]
        case .performance: ["sleep", "hibernate", "memory", "tabs", "battery"]
        case .features: ["dark pages", "ad blocker", "optional", "modules"]
        case .extensions: ["chrome", "add-ons", "plugins", "web store", "crx", "install"]
        case .agents: ["ai", "mcp", "claude", "codex", "chatgpt", "connect", "revoke", "pause"]
        case .updates: ["update", "nightly", "stable", "channel", "version"]
        }
    }

    /// Panes whose title or keywords contain every word of `query`, in sidebar order.
    /// `titles` lets the UI pass localized titles; it defaults to the English ones.
    public static func matching(_ query: String, titles: [SettingsPane: String] = [:]) -> [SettingsPane] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return allCases }
        return allCases.filter { pane in
            let haystack = ([titles[pane] ?? pane.englishTitle] + pane.keywords).joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    var englishTitle: String { self == .shortcuts ? "Keyboard Shortcuts" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}
