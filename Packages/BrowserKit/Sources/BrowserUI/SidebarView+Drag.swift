import BrowserCore
import SwiftUI

/// What a drag (`SidebarDrag`) needs to know about this sidebar, and what letting go does.
extension SidebarView {
    var liveContent: SidebarContent { SidebarContent(tabs: shown.tabs, library: shown.session.library) }

    var dragSource: SidebarDragSource { SidebarDragSource(drag: drag) { dragContext } }

    var dragContext: SidebarDrag.Context {
        let isIcons = model.settings.sidebarShowsIcons
        return SidebarDrag.Context(
            content: { liveContent },
            title: title(of:in:),
            isIcons: isIcons,
            map: isIcons ? iconMap(_:in:) : listMap(_:in:),
            frame: isIcons ? iconFrame(_:in:) : listFrame(_:in:),
            tileSize: {
                guard !isIcons else { return CGSize(width: SidebarIconColumn.iconWidth, height: SidebarIconColumn.iconHeight) }
                return CGSize(width: geometry(of: liveContent).tile(0).width, height: SidebarMetrics.tileHeight)
            },
            scroller: { landing, content in
                let frame = drag.contentFrame
                guard !isIcons else { return SidebarDrag.Scroller(rows: drag.tabRows, top: frame.minY, height: frame.height) }
                let geometry = geometry(of: content)
                return switch landing.place?.section {
                case .pinned: SidebarDrag.Scroller(rows: drag.pinnedRows, top: geometry.pinnedTop, height: geometry.pinnedHeight)
                case .tabs: SidebarDrag.Scroller(rows: drag.tabRows, top: geometry.listTop, height: geometry.listHeight)
                case .favorites, nil: nil
                }
            },
            outside: outside(_:at:),
            drop: drop(_:landing:outside:),
            cancel: { item in
                profileDrop.clear()
                guard let tab = item.tabID else { return }
                // A point over the sidebar: the page hides its hint.
                _ = chrome.trackPageDrop?(tab, CGPoint(x: drag.contentFrame.midX, y: drag.contentFrame.midY))
            }
        )
    }

    private func title(of item: SidebarMovable, in content: SidebarContent) -> String {
        switch item {
        case .folder(let name): return TabFolder.leaf(of: name)
        case .tab(let id):
            if let favorite = content.favorite(id) { return favorite.title }
            let title = content.tabs.tab(id)?.displayTitle(live: shown.state(of: id)?.title) ?? ""
            return title.isEmpty ? String(localized: "New Tab") : title
        }
    }

    private func listMap(_ item: SidebarMovable, in content: SidebarContent) -> SidebarDrag.Map? {
        guard let map = SidebarDragMap(dragging: item, in: content, allowsFavorites: !shown.isPrivate) else { return nil }
        return { point, middle, current in
            map.landing(x: point.x, y: point.y, rowY: middle, from: current) { geometry(of: liveContent.showing($0, of: item)) }
        }
    }

    private func listFrame(_ item: SidebarMovable, in content: SidebarContent) -> SidebarRect? {
        geometry(of: content).frame(of: item, in: content)
    }

    // MARK: As icons

    private func iconMap(_ item: SidebarMovable, in content: SidebarContent) -> SidebarDrag.Map? {
        guard case .tab(let id) = item, let map = SidebarIconMap(dragging: id, in: content, allowsFavorites: !shown.isPrivate) else { return nil }
        return { _, middle, _ in
            let offset = SidebarDrag.scrollOffset(of: drag.tabRows)
            return map.landing(y: middle - drag.contentFrame.minY + offset, shown: offset...(offset + max(0, drag.contentFrame.height)))
        }
    }

    private func iconFrame(_ item: SidebarMovable, in content: SidebarContent) -> SidebarRect? {
        guard case .tab(let id) = item, let top = SidebarIconColumn(content).top(of: id, in: content) else { return nil }
        let frame = drag.contentFrame
        return SidebarRect(x: frame.midX - SidebarIconColumn.iconWidth / 2, y: frame.minY + top - SidebarDrag.scrollOffset(of: drag.tabRows),
                           width: SidebarIconColumn.iconWidth, height: SidebarIconColumn.iconHeight)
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
    /// then another profile's icon. A favorite and a folder stay in their own profile.
    private func outside(_ item: SidebarDrag.Item, at point: CGPoint) -> SidebarDrag.Outside? {
        guard !item.startsAsTile, let tab = item.tabID else { return nil }
        let isOverPage = chrome.trackPageDrop?(tab, point) == true
        if isOverPage || model.windowUnderPointer() != nil {
            profileDrop.clear()
            return isOverPage ? .page : .window
        }
        return profileDrop.track(point, among: otherProfileIDs) ? .profile : nil
    }

    private func drop(_ item: SidebarDrag.Item, landing: SidebarLanding, outside: SidebarDrag.Outside?) async {
        let id = CommandValue.string(item.tabID?.uuidString ?? "")
        switch outside {
        case .page:
            _ = item.tabID.map { chrome.finishPageDrop?($0) }
        case .window:
            guard let other = model.windowUnderPointer(), let number = model.number(of: other) else { return }
            await finish(.tabsMoveToWindow, ["id": id, "window": .integer(number)])
        case .profile:
            guard let profile = profileDrop.finish() else { return }
            await finish(.tabsMoveToProfile, ["id": id, "profile": .string(profile.uuidString)])
        case nil:
            guard let place = landing.place else { return }
            var arguments: [String: CommandValue] = ["section": .string(place.section.rawValue)]
            if let folder = place.folder { arguments["folder"] = .string(folder) }
            if let before = place.before { arguments["before"] = .string(before.uuidString) }
            if let folder = place.beforeFolder { arguments["beforeFolder"] = .string(folder) }
            switch item.id {
            case .tab(let id):
                arguments["id"] = .string(id.uuidString)
                await finish(.tabsPlace, arguments)
            case .folder(let name):
                arguments["name"] = .string(name)
                await finish(.foldersPlace, arguments)
            }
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

    /// The profiles a tab can be dragged to: every one but this. None in a private window, and none to see on the icons.
    private var otherProfileIDs: [Profile.ID] {
        shown.isPrivate || model.settings.sidebarShowsIcons ? [] : model.profiles.profiles.map(\.id).filter { $0 != shown.profileID }
    }
}
