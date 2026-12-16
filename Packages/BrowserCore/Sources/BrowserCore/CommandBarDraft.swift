import Foundation

/// What was typed in a new-tab command bar (⌘T) that closed without opening anything. Opening
/// ⌘T again within a minute brings it back, selected, so a stray Escape or click loses nothing
/// and typing still replaces it.
public struct CommandBarDraft: Sendable, Equatable {
    public static let lifetime: TimeInterval = 60

    private var text = ""
    private var savedAt: Date?

    public init() {}

    public mutating func keep(_ text: String, at date: Date = Date()) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return clear() }
        self.text = text
        savedAt = date
    }

    public mutating func clear() {
        text = ""
        savedAt = nil
    }

    /// The draft, if it's recent enough to bring back.
    public func text(at date: Date = Date()) -> String? {
        guard let savedAt, date.timeIntervalSince(savedAt) < Self.lifetime, date >= savedAt else { return nil }
        return text
    }
}
