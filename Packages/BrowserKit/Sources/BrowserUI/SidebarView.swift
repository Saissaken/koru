import BrowserCore
import SwiftUI
import WebEngine

struct SidebarView: View {
    @Bindable var model: BrowserModel
    @State private var reorder = ReorderState<Tab.ID>()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TopRow(model: model)
            AddressPill(model: model)
            FavoritesGrid(model: model)
            ScrollView {
                // A plain VStack: dragging measures every row, which a lazy stack wouldn't lay out.
                let listed = model.listedTabs
                let order = listed.map(\.id)
                VStack(spacing: 2) {
                    ForEach(listed) { tab in
                        TabRow(
                            tab: tab,
                            state: model.state(of: tab.id),
                            isSelected: tab.id == model.tabs.selectedID,
                            isFavorite: model.isFavorite(tab.id),
                            isAgentTab: model.agent.tabs.contains(tab.id),
                            select: { model.select(tab.id) },
                            close: { model.close(tab.id) },
                            toggleFavorite: {
                                if let favorite = model.favorites.first(where: { $0.matches(tab.url) }) {
                                    model.removeFavorite(favorite.id)
                                } else {
                                    model.addFavorite(tab.id)
                                }
                            }
                        )
                        .reorderable(tab.id, in: order, state: reorder, space: "tabs") { id, index in
                            model.moveListedTab(id, to: index)
                        }
                    }
                    NewTabRow { model.newTab() }
                }
                .coordinateSpace(.named("tabs"))
            }
            .scrollIndicators(.never)
            AgentStatusBar(model: model)
            ProfileSwitcher(model: model)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(width: BrowserLayoutView.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The strip next to the window buttons: drags the window and holds back, forward and reload.
private struct TopRow: View {
    let model: BrowserModel

    var body: some View {
        let state = model.tabs.selectedID.flatMap(model.state(of:))
        HStack(spacing: 2) {
            Spacer()
            IconButton(symbol: "chevron.left", help: "Back", enabled: state?.canGoBack == true) { model.selectedPage?.goBack() }
            IconButton(symbol: "chevron.right", help: "Forward", enabled: state?.canGoForward == true) { model.selectedPage?.goForward() }
            if state?.isLoading == true {
                IconButton(symbol: "xmark", help: "Stop") { model.selectedPage?.stopLoading() }
            } else {
                IconButton(symbol: "arrow.clockwise", help: "Reload", enabled: model.tabs.selectedID != nil) { model.selectedPage?.reload() }
            }
        }
        .frame(height: 38)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }
}

private struct IconButton: View {
    let symbol: String
    let help: LocalizedStringKey
    var enabled = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(hovering && enabled ? 0.08 : 0)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
        .help(Text(help))
        .onHover { hovering = $0 }
    }
}

private struct NewTabRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus").frame(width: 16)
                Text("New Tab")
                Spacer()
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(hovering ? 0.06 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
