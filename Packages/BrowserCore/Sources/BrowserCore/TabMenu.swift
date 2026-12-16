import Foundation

/// What the tab context menu's commands work on. `listed` is the sidebar's list, top to bottom:
/// tabs a favorite holds live in their tiles, so they are never in it and never closed here.
public enum TabMenu {
    /// Close Other Tabs: every listed tab but `id`, top to bottom.
    public static func others(than id: Tab.ID, in listed: [Tab.ID]) -> [Tab.ID] {
        listed.filter { $0 != id }
    }

    /// Close Tabs Below: the listed tabs after `id`, top to bottom. Empty when `id` isn't listed.
    public static func below(_ id: Tab.ID, in listed: [Tab.ID]) -> [Tab.ID] {
        guard let index = listed.firstIndex(of: id) else { return [] }
        return Array(listed[(index + 1)...])
    }

    /// Duplicate Tab: a new tab on the same page, with its title, folder and container. Nil for a blank tab.
    public static func duplicate(of tab: Tab, at date: Date = Date()) -> Tab? {
        guard let url = tab.url else { return nil }
        return Tab(url: url, title: tab.title, lastActiveAt: date, folder: tab.folder, containerID: tab.containerID)
    }

    /// The longest name Rename Tab keeps; a pasted paragraph is cut there.
    public static let maxTabNameLength = 200

    /// Rename Tab: the name to keep, trimmed and on one line. Nil when nothing is left, which
    /// gives the tab back its page's title.
    public static func tabName(_ text: String?) -> String? {
        guard let text else { return nil }
        let oneLine = text.components(separatedBy: .newlines).joined(separator: " ")
        let trimmed = oneLine.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxTabNameLength)).trimmingCharacters(in: .whitespaces)
    }
}
