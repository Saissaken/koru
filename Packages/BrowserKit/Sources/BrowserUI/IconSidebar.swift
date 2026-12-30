import BrowserCore
import SwiftUI

/// The sidebar folded to a column of site icons (`sidebar.showIcons`, or drag its edge narrow):
/// New Tab on top, then the favorites, the pinned tabs and the others, each a click away. Hover
/// shows the title, and an icon drags anywhere in the column (`SidebarDrag`).
struct IconSidebar: View {
    let model: BrowserModel
    /// Room for the window buttons, which sit at the top of the sidebar.
    let topRowHeight: CGFloat
    /// What to show: while an icon is dragged, the column as it will be after the drop.
    let content: SidebarContent
    let source: SidebarDragSource
    @Environment(\.browserWindow) private var window

    private var shown: WindowContent { model.content(of: window) }

    var body: some View {
        let shown = self.shown
        let favorites = content.favorites
        let column = SidebarIconColumn(content)
        let drag = source.drag
        VStack(spacing: 6) {
            Color.clear
                .frame(height: topRowHeight)
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
            IconSidebarButton(symbol: "plus", help: "New Tab") { run(.tabsNew) }
            ScrollView {
                VStack(spacing: SidebarIconColumn.spacing) {
                    ForEach(favorites) { favorite in icon(favorite, in: column) }
                    if column.hasLine(above: .pinned) { line }
                    ForEach(column.pinned) { tab in icon(tab, in: column) }
                    if column.hasLine(above: .tabs) { line }
                    ForEach(column.tabs) { tab in icon(tab, in: column) }
                }
                .frame(maxWidth: .infinity)
                .background { SidebarAnchor { drag.tabRows = $0 } }
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SidebarDrag.space)) } action: { drag.contentFrame = $0 }
            DownloadsIndicator(model: model, size: CGSize(width: 38, height: 30))
            IconSidebarButton(symbol: "sidebar.left", help: "Show Names") { run(.sidebarShowIcons, ["on": .boolean(false)]) }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opensDroppedItems(model)
        .motion(Motion.standard, value: column)
    }

    private var line: some View { Divider().frame(width: 28, height: 1).padding(.vertical, 2) }

    /// A favorite opens or goes back to its own tab, as in the grid.
    private func icon(_ favorite: Favorite, in column: SidebarIconColumn) -> some View {
        let selected = favorite.tabID != nil && favorite.tabID == shown.tabs.selectedID
        let title = favorite.title.isEmpty ? AddressInput.display(favorite.url) : favorite.title
        return iconButton(url: favorite.url, title: title, selected: selected) {
            run(.favoritesOpen, ["id": .string(favorite.id.uuidString)])
        }
        .opacity(favorite.tabID == nil ? 0.7 : 1)
        .sidebarDraggable(favorite.id, in: column.favorites, radius: CornerRadius.row, source: source) { id, index in
            run(.favoritesMove, ["id": .string(id.uuidString), "index": .integer(index)])
        }
        .transition(.row)
        .id(favorite.id)
    }

    private func icon(_ tab: Tab, in column: SidebarIconColumn) -> some View {
        let tabs = tab.isPinned ? column.pinned : column.tabs
        return iconButton(url: tab.url, title: tab.displayTitle, selected: tab.id == shown.tabs.selectedID) {
            run(.tabsSelect, ["id": .string(tab.id.uuidString)])
        }
        .sidebarDraggable(tab.id, in: tabs.map(\.id), radius: CornerRadius.row, source: source) { id, index in
            // The tab it goes before once it's taken out of its place.
            let others = tabs.filter { $0.id != id }
            var arguments: [String: CommandValue] = ["id": .string(id.uuidString), "section": .string(tab.isPinned ? "pinned" : "tabs")]
            if index < others.count { arguments["before"] = .string(others[index].id.uuidString) }
            run(.tabsPlace, arguments)
        }
        .transition(.row)
        .id(tab.id)
    }

    private func iconButton(url: URL?, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        // A tap, not a Button, so letting go after a drag never opens it.
        FaviconView(url: url, size: 18, keepsOnDisk: !shown.isPrivate)
            .frame(width: SidebarIconColumn.iconWidth, height: SidebarIconColumn.iconHeight)
            .background { RowHighlight(isSelected: selected) }
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .activatesFromKeyboard(activate: action)
            .help(title)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }

    private func run(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) {
        model.perform(CommandInvocation(id, arguments))
    }
}

private struct IconSidebarButton: View {
    let symbol: String
    let help: LocalizedStringKey
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 30)
                .background { RowHighlight(isSelected: false, hovering: hovering) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(help))
        .accessibilityLabel(Text(help))
        .onHover { hovering = $0 }
    }
}
