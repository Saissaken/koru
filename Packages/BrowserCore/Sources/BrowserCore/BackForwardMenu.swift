import Foundation

/// One page in a tab's back or forward history, for the menu on Back and Forward and for agents.
public struct BackForwardItem: Codable, Hashable, Sendable {
    /// Steps from the current page: -1 is the page Back opens, 1 the page Forward opens.
    public var offset: Int
    public var title: String
    public var url: URL

    public init(offset: Int, title: String, url: URL) {
        self.offset = offset
        self.title = title
        self.url = url
    }
}

/// The list you get by holding or right-clicking Back or Forward, nearest page first, like Safari.
public enum BackForwardMenu {
    /// More than this is a scroll nobody reads; the rest is still reachable one step at a time.
    public static let maxItems = 20

    /// - Parameters:
    ///   - back: the pages behind the current one, nearest first.
    ///   - forward: the pages ahead of it, nearest first.
    public static func entries(back: [(title: String, url: URL)], forward: [(title: String, url: URL)]) -> (back: [BackForwardItem], forward: [BackForwardItem]) {
        func list(_ pages: [(title: String, url: URL)], sign: Int) -> [BackForwardItem] {
            pages.prefix(maxItems).enumerated().map { index, page in
                BackForwardItem(offset: sign * (index + 1), title: title(page.title, url: page.url), url: page.url)
            }
        }
        return (list(back, sign: -1), list(forward, sign: 1))
    }

    /// ⌘-click Back or Forward: the page `offset` steps from `tab`'s, as a new tab in the same
    /// folder and container. Nil when the history has no such page.
    public static func newTab(at offset: Int, in entries: (back: [BackForwardItem], forward: [BackForwardItem]),
                              from tab: Tab, at date: Date = Date()) -> Tab? {
        guard let item = (offset < 0 ? entries.back : entries.forward).first(where: { $0.offset == offset }) else { return nil }
        return Tab(url: item.url, title: item.title, lastActiveAt: date, folder: tab.folder, containerID: tab.containerID)
    }

    /// The page's title, or its address without the scheme when it has none.
    public static func title(_ raw: String, url: URL) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? LinkPreview.text(for: url) : trimmed
    }
}
