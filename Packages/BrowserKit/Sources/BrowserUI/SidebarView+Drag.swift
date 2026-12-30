import BrowserCore
import SwiftUI

/// What a drag (`SidebarDrag`) needs to know about this sidebar, and what letting go does.
extension SidebarView {
    var liveContent: SidebarContent { SidebarContent(tabs: shown.tabs, library: shown.session.library) }

    var dragSource: SidebarDragSource { SidebarDragSource(drag: drag) { dragContext } }

    var dragContext: SidebarDrag.Context {
        SidebarDrag.Context(
            content: { liveContent },
            geometry: geometry(of:),
            title: { content, id in
                if let favorite = content.favorite(id) { return favorite.title }
                let title = content.tabs.tab(id)?.displayTitle(live: shown.state(of: id)?.title) ?? ""
                return title.isEmpty ? String(localized: "New Tab") : title
            },
            allowsFavorites: !shown.isPrivate,
            outside: outside(_:at:),
            drop: drop(_:landing:outside:),
            cancel: { item in
                profileDrop.clear()
                // A point over the sidebar: the page hides its hint.
                _ = chrome.trackPageDrop?(item.tabID, CGPoint(x: drag.contentFrame.midX, y: drag.contentFrame.midY))
            }
        )
    }

    /// Where each group is when the sidebar shows `content`.
    private func geometry(of content: SidebarContent) -> SidebarGeometry {
        let count = content.favorites.count
        let everyday = PinnedRoom.height(of: content.layout(.tabs).rows)
        let needed = PinnedRoom.height(of: content.layout(.pinned).rows)
        let frame = drag.contentFrame
        var geometry = SidebarGeometry(
            x: frame.minX, top: frame.minY, width: frame.width,
            favoritesHeight: count > 0 ? SidebarMetrics.gridHeight(count) : shown.isPrivate ? 0 : SidebarMetrics.hintHeight,
            pinnedHeight: needed > 0 ? pinnedRoom(for: needed, favorites: count, everyday: everyday) : 0,
            listHeight: 0,
            pinnedOffset: SidebarDrag.scrollOffset(of: drag.pinnedRows), listOffset: SidebarDrag.scrollOffset(of: drag.tabRows),
            isRightToLeft: layoutDirection == .rightToLeft
        )
        let archive = shown.archivedTabs.isEmpty ? 0 : archiveHeight + PinnedRoom.gap
        geometry.listHeight = max(0, frame.maxY - archive - geometry.listTop)
        return geometry
    }

    /// The page's edge first, where the tab joins the split; then another window under the pointer,
    /// then another profile's icon. A favorite stays in its own profile.
    private func outside(_ item: SidebarDrag.Item, at point: CGPoint) -> SidebarDrag.Outside? {
        guard !item.startsAsTile else { return nil }
        let isOverPage = chrome.trackPageDrop?(item.tabID, point) == true
        if isOverPage || model.windowUnderPointer() != nil {
            profileDrop.clear()
            return isOverPage ? .page : .window
        }
        return profileDrop.track(point, among: otherProfileIDs) ? .profile : nil
    }

    private func drop(_ item: SidebarDrag.Item, landing: SidebarLanding, outside: SidebarDrag.Outside?) async {
        let id = CommandValue.string(item.id.uuidString)
        switch outside {
        case .page:
            _ = chrome.finishPageDrop?(item.tabID)
        case .window:
            guard let other = model.windowUnderPointer(), let number = model.number(of: other) else { return }
            await finish(.tabsMoveToWindow, ["id": id, "window": .integer(number)])
        case .profile:
            guard let profile = profileDrop.finish() else { return }
            await finish(.tabsMoveToProfile, ["id": id, "profile": .string(profile.uuidString)])
        case nil:
            guard let place = landing.place else { return }
            var arguments: [String: CommandValue] = ["id": id, "section": .string(place.section.rawValue)]
            if let folder = place.folder { arguments["folder"] = .string(folder) }
            if let before = place.before { arguments["before"] = .string(before.uuidString) }
            await finish(.tabsPlace, arguments)
        }
    }

    /// Runs the command and waits for it, so the card settles where the tab really went.
    private func finish(_ id: CommandID, _ arguments: [String: CommandValue]) async {
        do {
            try await model.run(CommandInvocation(id, arguments))
        } catch {
            model.showToast(BrowserModel.message(for: error), symbol: "exclamationmark.triangle.fill")
        }
    }

    /// The profiles a tab can be dragged to: every one but this. None in a private window.
    private var otherProfileIDs: [Profile.ID] {
        shown.isPrivate ? [] : model.profiles.profiles.map(\.id).filter { $0 != shown.profileID }
    }
}
