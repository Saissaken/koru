import BrowserCore
import SwiftUI

/// How tall the pinned tabs are, by themselves and next to the tabs below the line
/// (`SidebarRoom` decides who gets what).
enum PinnedRoom {
    private static let spacing: CGFloat = 2
    /// Between the sidebar's parts.
    static let gap: CGFloat = 10
    /// What the open tabs keep even with none open: one row, to drop a tab on or double-click.
    private static let leastEveryday: CGFloat = 32

    /// `content` is the height the favorites, both lists and the Archive share; `everyday` is what
    /// the rows below the line need, and `archive` the Archive's height, 0 without one.
    static func height(for pinned: CGFloat, in content: CGFloat, favorites: Int, everyday: CGFloat, archive: CGFloat) -> CGFloat {
        let tileRows = CGFloat((favorites + 3) / 4)
        // The tiles, then the line (18), New Tab (32) and the gaps around them.
        let taken = max(36, tileRows * 52 - 8) + 50 + 3 * gap + (archive > 0 ? archive + gap : 0)
        // The open tabs scroll clear of the fade at their end, so they need that much more.
        return SidebarRoom.pinned(needs: pinned, everyday: max(leastEveryday, everyday) + ListFade.height, free: content - taken)
    }

    /// What the rows need: 32 points a tab, 28 a folder's header.
    static func height(of rows: [SidebarRow]) -> CGFloat {
        rows.reduce(-spacing) { total, row in
            if case .folder = row { total + 28 + spacing } else { total + 32 + spacing }
        }
    }
}

/// A list that goes on past its bottom edge fades out there, instead of a row cut in half.
struct ListFade: ViewModifier {
    static let height: CGFloat = 14
    var isOn = true

    func body(content: Content) -> some View {
        content.mask {
            VStack(spacing: 0) {
                // Wide on purpose: a lifted row's shadow isn't cut at the sides.
                Rectangle()
                LinearGradient(colors: [.black, isOn ? .clear : .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.height)
            }
            .padding(.horizontal, -8)
            .padding(.top, isOn ? -8 : -400)
            .padding(.bottom, isOn ? 0 : -400)
        }
    }
}

extension SidebarView {
    /// Pinned tabs with their folders, above the line. A tab from the list dropped on them or on the
    /// line is pinned; a pinned tab dragged below the line is unpinned. Favorites take drops only
    /// above them. The list scrolls by itself only when the sidebar has no room left for all of it;
    /// `everyday` is what the rows below the line need.
    func pinnedSection(everyday: CGFloat) -> some View {
        let layout = shown.tabs.pinnedLayout(for: shown.pinnedTabs)
        let rows = layout.rows
        let needed = PinnedRoom.height(of: rows)
        let room = PinnedRoom.height(for: needed, in: contentHeight, favorites: shown.favorites.count, everyday: everyday,
                                     archive: shown.archivedTabs.isEmpty ? 0 : archiveHeight)
        let hasEveryday = !shown.unpinnedTabs.isEmpty
        return VStack(spacing: 2) {
            if !rows.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView { pinnedRows(layout, rows: rows, hasEveryday: hasEveryday) }
                        .scrollIndicators(.never)
                        .scrollDisabled(needed <= room)
                        .scrollClipDisabled(needed <= room)
                        .contentMargins(.bottom, needed <= room ? 0 : ListFade.height, for: .scrollContent)
                        // Up to its share, less when the window shrinks at once: nothing is pushed out of it.
                        .frame(minHeight: 0, maxHeight: room)
                        .modifier(ListFade(isOn: needed > room))
                        .onChange(of: shown.tabs.selectedID) { _, id in
                            guard let id, layout.tabs.contains(where: { $0.id == id }) else { return }
                            withAnimation(Motion.resolved(Motion.standard)) { proxy.scrollTo(id) }
                        }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { folderDrop.visiblePinned = $0 }
                // Another profile starts at the top of its own list.
                .id(shown.profileID)
            }
            PinLine(isTargeted: pinDrop.isTargeted, isEmpty: rows.isEmpty,
                    cleanUp: hasEveryday ? { withAnimation(Motion.resolved(Motion.standard)) { run(.tabsCleanUp) } } : nil)
        }
        .background {
            if pinDrop.isTargeted && !rows.isEmpty {
                RoundedRectangle(cornerRadius: CornerRadius.row + 2, style: .continuous)
                    .fill(Color.accentColor.opacity(0.1))
                    .padding(-4)
                    .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: rows.map(\.id))
        // Tabs opened or closed below move the line smoothly when they change its share.
        .motion(Motion.standard, value: everyday)
        .motion(Motion.quick, value: pinDrop.isTargeted)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { zone in
            pinDrop.zone = zone
            favoritesDrop.listTop = zone.minY
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Pinned Tabs"))
    }

    private func pinnedRows(_ layout: SidebarLayout, rows: [SidebarRow], hasEveryday: Bool) -> some View {
        let tabs = shown.tabs
        let order = layout.tabs.map(\.id)
        let context = rowContext
        return LazyVStack(spacing: 2) {
            ForEach(rows) { row in
                switch row {
                case .folder(let header):
                    folderHeader(header, folders: context.folders)
                case let .tab(tab, _, depth):
                    tabRow(tab, context, hasOtherTabs: hasEveryday, hasTabsBelow: false)
                        .id(tab.id)
                        .opacity(pinDrop.isLeaving && pinnedReorder.dragging == tab.id ? 0.6 : 1)
                        .padding(.leading, Self.indent * CGFloat(depth))
                        .reorderable(tab.id, in: order, state: pinnedReorder, outside: unpinning) { id, index in
                            // As below the line: under a folder's tab is in that folder.
                            let folder = tabs.folder(dropping: id, at: index, in: layout) ?? ""
                            run(.tabsPin, ["id": .string(id.uuidString), "position": .integer(tabs.pinnedPosition(placing: id, at: index, in: layout)),
                                           "folder": .string(folder)])
                        }
                        .transition(.row)
                }
            }
        }
        .coordinateSpace(.named("pinned"))
    }

    /// A pinned tab dragged below the line comes back to the list; onto a folder's header, it goes
    /// in that folder; onto another profile's icon, it moves to that profile; onto another window,
    /// to that window.
    private var unpinning: OutsideDrop<Tab.ID> {
        OutsideDrop(group: "pinned", space: FavoritesDrop.space) { id, point in
            if model.windowUnderPointer() != nil {
                pinDrop.clear()
                profileDrop.clear()
                folderDrop.clear()
                return true
            }
            if profileDrop.track(point, among: otherProfileIDs) {
                pinDrop.clear()
                folderDrop.clear()
                return true
            }
            let folder = shown.tabs.tab(id)?.folder
            if folderDrop.track(point, accepts: { $0 != folder }) != nil {
                pinDrop.clear()
                return true
            }
            return pinDrop.trackLeaving(point)
        } drop: { id in
            if moveToWindowUnderPointer(id) { return true }
            if moveToDroppedProfile(id) { return true }
            if let folder = folderDrop.finish() {
                run(.tabsMoveToFolder, ["id": .string(id.uuidString), "folder": .string(folder)])
                return true
            }
            guard pinDrop.finishLeaving() else { return false }
            withAnimation(Motion.resolved(Motion.standard)) { run(.tabsUnpin, ["id": .string(id.uuidString)]) }
            return true
        }
    }
}
