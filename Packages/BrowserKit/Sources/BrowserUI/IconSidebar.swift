import BrowserCore
import SwiftUI

/// The sidebar folded to a column of site icons (`sidebar.showIcons`, or drag its edge narrow):
/// New Tab on top, then the pinned tabs and the others, each a click away. Hover shows the title.
struct IconSidebar: View {
    let model: BrowserModel
    /// Room for the window buttons, which sit at the top of the sidebar.
    let topRowHeight: CGFloat

    var body: some View {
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
                    ForEach(pinned) { tab in icon(tab) }
                    if !pinned.isEmpty, !others.isEmpty { Divider().frame(width: 28).padding(.vertical, 2) }
                    ForEach(others) { tab in icon(tab) }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            IconSidebarButton(symbol: "sidebar.left", help: "Show Names") { run(.sidebarShowIcons, ["on": .boolean(false)]) }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opensDroppedItems(model)
        .motion(Motion.standard, value: pinned.map(\.id) + others.map(\.id))
    }

    private func icon(_ tab: Tab) -> some View {
        let selected = tab.id == model.tabs.selectedID
        return Button { run(.tabsSelect, ["id": .string(tab.id.uuidString)]) } label: {
            FaviconView(url: tab.url, size: 18, keepsOnDisk: !model.isPrivate)
                .frame(width: 38, height: 34)
                .background {
                    RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                        .fill(selected ? Color.primary.opacity(0.12) : Color.clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tab.displayTitle)
        .accessibilityLabel(Text(tab.displayTitle))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .transition(.row)
        .id(tab.id)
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
