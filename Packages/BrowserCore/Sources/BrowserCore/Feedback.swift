import Foundation

/// What a person sends from "Send Feedback". There's no server: Koru opens a GitHub page
/// already filled in, and the person reviews and posts it there. Bugs go to Issues; ideas and
/// everything else go to Discussions, where others can see and vote on them.
public enum FeedbackKind: String, CaseIterable, Codable, Sendable {
    case bug
    case idea
    case other
}

/// The few facts Koru adds by itself. Never anything about the person or their pages.
public struct FeedbackEnvironment: Hashable, Codable, Sendable {
    /// The build number, like "33".
    public var appVersion: String
    /// nightly, stable or dev.
    public var channel: String
    /// Like "26.1" or "15.4.1".
    public var macOS: String

    public init(appVersion: String, channel: String, macOS: String) {
        self.appVersion = appVersion
        self.channel = channel
        self.macOS = macOS
    }

    public init(appVersion: String, channel: String, macOS: OperatingSystemVersion) {
        let patch = macOS.patchVersion == 0 ? "" : ".\(macOS.patchVersion)"
        self.init(appVersion: appVersion, channel: channel, macOS: "\(macOS.majorVersion).\(macOS.minorVersion)\(patch)")
    }

    /// "Koru 33 (nightly)".
    public var appDescription: String { "Koru \(appVersion) (\(channel))" }
    /// "macOS 26.1".
    public var macOSDescription: String { "macOS \(macOS)" }
}

public struct Feedback: Hashable, Sendable {
    public static let repository = "Saissaken/koru"
    /// The issue form in `.github/ISSUE_TEMPLATE/`.
    public static let bugTemplate = "bug.yml"
    /// GitHub refuses very long addresses; text past this is cut.
    public static let maxURLLength = 7_000
    public static let maxTitleLength = 80

    public var kind: FeedbackKind
    public var title: String
    public var details: String
    public var hasScreenshot: Bool
    public var environment: FeedbackEnvironment

    public init(kind: FeedbackKind, title: String = "", details: String, hasScreenshot: Bool = false, environment: FeedbackEnvironment) {
        self.kind = kind
        self.title = title
        self.details = details
        self.hasScreenshot = hasScreenshot
        self.environment = environment
    }

    /// Whether there's anything to send.
    public var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The title as given, or the first line of the text, shortened.
    public var effectiveTitle: String {
        let given = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = given.isEmpty
            ? details.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            : given
        guard source.count > Self.maxTitleLength else { return source }
        return String(source.prefix(Self.maxTitleLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// The GitHub page that opens filled in. Text too long for an address is cut.
    public var url: URL {
        let full = details.trimmingCharacters(in: .whitespacesAndNewlines)
        var url = Self.url(for: self, details: full)
        guard url.utf8.count > Self.maxURLLength else { return URL(string: url)! }
        // Keep the longest start of the text that fits. Characters encode to 1 to 12 bytes, so search.
        let cut = { (count: Int) in Self.url(for: self, details: count == 0 ? "" : String(full.prefix(count)) + "…") }
        var fits = 0
        var tooLong = full.count
        while tooLong - fits > 1 {
            let middle = (fits + tooLong) / 2
            if cut(middle).utf8.count <= Self.maxURLLength { fits = middle } else { tooLong = middle }
        }
        url = cut(fits)
        return URL(string: url)!
    }

    /// The text Koru puts in a discussion, with the versions at the end.
    static func discussionBody(_ details: String, hasScreenshot: Bool, environment: FeedbackEnvironment) -> String {
        var lines = [details]
        if hasScreenshot { lines.append("**Screenshot:** Koru put it on your clipboard. Paste it here with ⌘V.") }
        lines.append("---\n_Sent from \(environment.appDescription) on \(environment.macOSDescription)._")
        return lines.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private static func url(for feedback: Feedback, details: String) -> String {
        let base = "https://github.com/\(repository)/"
        let environment = feedback.environment
        switch feedback.kind {
        case .bug:
            var items: [(String, String)] = [
                ("template", bugTemplate),
                ("title", feedback.effectiveTitle),
                ("what", details),
                ("version", environment.appDescription),
                ("macos", environment.macOSDescription),
            ]
            if feedback.hasScreenshot { items.append(("screenshot", "Koru put it on your clipboard. Paste it here with ⌘V.")) }
            return base + "issues/new?" + query(items)
        case .idea, .other:
            let items: [(String, String)] = [
                ("category", feedback.kind == .idea ? "ideas" : "general"),
                ("title", feedback.effectiveTitle),
                ("body", discussionBody(details, hasScreenshot: feedback.hasScreenshot, environment: environment)),
            ]
            return base + "discussions/new?" + query(items)
        }
    }

    /// Strict encoding: only unreserved characters stay, so `&`, `=`, `+` and `#` in text survive.
    private static func query(_ items: [(String, String)]) -> String {
        var allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        allowed.insert(charactersIn: "-._~")
        return items.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
    }
}

/// What `app.feedback` answers with.
public struct FeedbackInfo: Codable, Hashable, Sendable {
    public var kind: FeedbackKind
    public var title: String
    public var url: URL

    public init(_ feedback: Feedback) {
        kind = feedback.kind
        title = feedback.effectiveTitle
        url = feedback.url
    }
}
