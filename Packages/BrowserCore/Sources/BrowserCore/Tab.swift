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
    /// The name the person gave the tab (`tabs.rename`). Wins over the page's title; nil keeps it.
    public var customTitle: String?
    /// The container whose sign-ins it uses (`tabs.openInContainer`). Nil: the profile's own.
    public var containerID: UUID?
    /// The page a pinned tab keeps (`tabs.pin`): it sits above the line, is never archived, and
    /// closing it takes it back here. Nil for a tab that isn't pinned.
    public var pinnedURL: URL?
    /// A note the person wrote on the tab (`tabs.setNote`), shown under its row's name and on
    /// hover. Nil without one. Always `TabNote.cleaned`.
    public var note: String?
    /// An agent opened it (`TabList.openForAgent`), or a page in an agent's tab did. Saved, so a
    /// relaunch never puts an agent's tab on screen in place of the person's. Nil for the person's.
    public var openedByAgent: Bool?

    public init(
        id: UUID = UUID(), url: URL? = nil, title: String = "", lastActiveAt: Date = Date(), folder: String? = nil, openerID: UUID? = nil,
        customTitle: String? = nil, containerID: UUID? = nil, pinnedURL: URL? = nil, note: String? = nil
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.lastActiveAt = lastActiveAt
        self.folder = folder
        self.openerID = openerID
        self.customTitle = TabMenu.tabName(customTitle)
        self.containerID = containerID
        self.pinnedURL = pinnedURL
        self.note = TabNote.cleaned(note)
    }

    public var isPinned: Bool { pinnedURL != nil }
    public var isAgents: Bool { openedByAgent == true }

    /// Title to show: the name the person gave it, else the page's title, else the host.
    /// Empty for a blank tab.
    public var displayTitle: String {
        if let customTitle = TabMenu.tabName(customTitle) { return customTitle }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return url?.host ?? ""
    }

    /// `displayTitle` with the page's live title, which can be newer than `title`: a title change
    /// alone isn't written to the tab list at once (AR-05). An empty or missing one keeps `title`.
    public func displayTitle(live: String?) -> String {
        guard let live, !live.isEmpty else { return displayTitle }
        var tab = self
        tab.title = live
        return tab.displayTitle
    }
}
