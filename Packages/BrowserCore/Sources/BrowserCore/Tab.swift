import Foundation

/// A tab as the browser remembers it. The live web view lives in WebEngine.
public struct Tab: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var url: URL?
    public var title: String
    public var lastActiveAt: Date

    public init(id: UUID = UUID(), url: URL? = nil, title: String = "", lastActiveAt: Date = Date()) {
        self.id = id
        self.url = url
        self.title = title
        self.lastActiveAt = lastActiveAt
    }

    /// Title to show, falling back to the host. Empty for a blank tab.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return url?.host ?? ""
    }
}
