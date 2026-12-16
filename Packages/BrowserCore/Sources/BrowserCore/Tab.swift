import Foundation

/// A tab as the browser remembers it. The live web view lives in WebEngine.
public struct Tab: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var url: URL?
    public var title: String
    public var lastActiveAt: Date
    /// The folder it's filed under in the sidebar, like "Work / Docs". Nil at the top level.
    public var folder: String?
    /// The tab whose page opened this one (a link or `window.open`). Keeps a page's links together.
    public var openerID: UUID?

    public init(
        id: UUID = UUID(), url: URL? = nil, title: String = "", lastActiveAt: Date = Date(), folder: String? = nil, openerID: UUID? = nil
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.lastActiveAt = lastActiveAt
        self.folder = folder
        self.openerID = openerID
    }

    /// Title to show, falling back to the host. Empty for a blank tab.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return url?.host ?? ""
    }
}
