import BrowserCore
import SwiftUI

/// The sidebar folded to a column of site icons (`sidebar.showIcons`, or drag its edge narrow):
/// New Tab on top, then the favorites, the pinned tabs and the others, each a click away. Hover
/// shows the title.
struct IconSidebar: View {
    let model: BrowserModel
    /// Room for the window buttons, which sit at the top of the sidebar.
    let topRowHeight: CGFloat

    var body: some View {
        let favorites = model.favorites
        let pinned = model.pinnedTabs
        let others = model.unpinnedTabs
        VStack(spacing: 6) {
            Color.clear
                .frame(height: topRowHeight)
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
            IconSidebarButton(symbol: "plus", help: "New Tab") { run(.tabsNew) }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(favorites) { favorite in icon(favorite) }
                    if !favorites.isEmpty, !(pinned.isEmpty && others.isEmpty) { line }
                    ForEach(pinned) { tab in icon(tab) }
                    if !pinned.isEmpty, !others.isEmpty { line }
                    ForEach(others) { tab in icon(tab) }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            DownloadsIndicator(model: model, size: CGSize(width: 38, height: 30))
            IconSidebarButton(symbol: "sidebar.left", help: "Show Names") { run(.sidebarShowIcons, ["on": .boolean(false)]) }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opensDroppedItems(model)
        .motion(Motion.standard, value: pinned.map(\.id) + others.map(\.id))
    }

    private var line: some View { Divider().frame(width: 28).padding(.vertical, 2) }

    /// A favorite opens or goes back to its own tab, as in the grid.
    private func icon(_ favorite: Favorite) -> some View {
        let selected = favorite.tabID != nil && favorite.tabID == model.tabs.selectedID
        let title = favorite.title.isEmpty ? AddressInput.display(favorite.url) : favorite.title
        return iconButton(url: favorite.url, title: title, selected: selected) {
            run(.favoritesOpen, ["id": .string(favorite.id.uuidString)])
        }
        .opacity(favorite.tabID == nil ? 0.7 : 1)
        .id(favorite.id)
    }

    private func icon(_ tab: Tab) -> some View {
        iconButton(url: tab.url, title: tab.displayTitle, selected: tab.id == model.tabs.selectedID) {
            run(.tabsSelect, ["id": .string(tab.id.uuidString)])
        }
        .transition(.row)
        .id(tab.id)
    }

    private func iconButton(url: URL?, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            FaviconView(url: url, size: 18, keepsOnDisk: !model.isPrivate)
                .frame(width: 38, height: 34)
                .background {
                    RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                        .fill(selected ? Color.primary.opacity(0.12) : Color.clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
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
                .background {
                    RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                        .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(help))
        .accessibilityLabel(Text(help))
        .onHover { hovering = $0 }
    }
}
