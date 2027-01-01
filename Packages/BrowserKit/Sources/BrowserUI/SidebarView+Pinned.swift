import BrowserCore
import SwiftUI

/// How tall the pinned tabs are, by themselves and next to the tabs below the line
/// (`SidebarRoom` decides who gets what).
enum PinnedRoom {
    /// Between the sidebar's parts.
    static let gap: CGFloat = SidebarMetrics.gap
    /// What the open tabs keep even with none open: one row, to drop a tab on or double-click.
    private static let leastEveryday: CGFloat = 32

    /// `content` is the height the favorites, both lists and the Archive share; `everyday` is what
    /// the rows below the line need, and `archive` the Archive's height, 0 without one.
    static func height(for pinned: CGFloat, in content: CGFloat, favorites: Int, everyday: CGFloat, archive: CGFloat) -> CGFloat {
        // The tiles, then the line (18), New Tab (32) and the gaps around them.
        let taken = max(SidebarMetrics.hintHeight, SidebarMetrics.gridHeight(favorites)) + 50 + 3 * gap + (archive > 0 ? archive + gap : 0)
        // The open tabs scroll clear of the fade at their end, so they need that much more.
        return SidebarRoom.pinned(needs: pinned, everyday: max(leastEveryday, everyday) + ListFade.height, free: content - taken)
    }

    /// What the rows need: the same for a tab and a folder's header.
    static func height(of rows: [SidebarRow]) -> CGFloat { SidebarMetrics.height(of: rows) }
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

extension View {
    /// The space under a row, part of the row: a lazy list that spaces its rows itself counts one
    /// space too many when it jumps to its end. The list takes back the one under its last row.
    func sidebarRowGap() -> some View { padding(.bottom, SidebarMetrics.rowSpacing) }
}

extension SidebarView {
    /// Pinned tabs with their folders, above the line. The list scrolls by itself only when the
    /// sidebar has no room left for all of it; `everyday` is what the rows below the line need.
    func pinnedSection(_ content: SidebarContent, everyday: CGFloat) -> some View {
        let layout = content.layout(.pinned)
        let rows = layout.rows
        let needed = PinnedRoom.height(of: rows)
        let room = pinnedRoom(for: needed, favorites: content.favorites.count, everyday: everyday)
        let hasEveryday = !shown.unpinnedTabs.isEmpty
        return VStack(spacing: SidebarMetrics.rowSpacing) {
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
                // Another profile starts at the top of its own list.
                .id(shown.profileID)
            }
            PinLine(cleanUp: hasEveryday ? { withAnimation(Motion.resolved(Motion.standard)) { run(.tabsCleanUp) } } : nil)
        }
        .motion(Motion.standard, value: rows.map(\.id))
        // Tabs opened or closed below move the line smoothly when they change its share.
        .motion(Motion.standard, value: everyday)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Pinned Tabs"))
    }

    /// The height pinned rows that need `needed` get.
    func pinnedRoom(for needed: CGFloat, favorites: Int, everyday: CGFloat) -> CGFloat {
        PinnedRoom.height(for: needed, in: contentHeight, favorites: favorites, everyday: everyday,
                          archive: shown.archivedTabs.isEmpty ? 0 : archiveHeight)
    }

    private func pinnedRows(_ layout: SidebarLayout, rows: [SidebarRow], hasEveryday: Bool) -> some View {
        let tabs = shown.tabs
        let order = layout.tabs.map(\.id)
        let context = rowContext
        return LazyVStack(spacing: 0) {
            ForEach(rows) { row in
                switch row {
                case .folder(let header):
                    folderHeader(header, folders: context.folders).sidebarRowGap()
                case let .tab(tab, _, depth):
                    tabRow(tab, context, hasOtherTabs: hasEveryday, hasTabsBelow: false)
                        .id(tab.id)
                        .sidebarDraggable(tab.id, in: order, radius: CornerRadius.row, source: dragSource) { id, index in
                            // As below the line: under a folder's tab is in that folder.
                            let folder = tabs.folder(dropping: id, at: index, in: layout) ?? ""
                            run(.tabsPin, ["id": .string(id.uuidString), "position": .integer(tabs.pinnedPosition(placing: id, at: index, in: layout)),
                                           "folder": .string(folder)])
                        }
                        .padding(.leading, SidebarMetrics.indent * CGFloat(depth))
                        .sidebarRowGap()
                        .transition(.row)
                }
            }
        }
        .padding(.bottom, -SidebarMetrics.rowSpacing)
        .background { SidebarAnchor { drag.pinnedRows = $0 } }
    }
}
