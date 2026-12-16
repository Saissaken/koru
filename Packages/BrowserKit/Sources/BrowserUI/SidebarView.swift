import BrowserCore
import SwiftUI
import WebEngine

struct SidebarView: View {
    @Bindable var model: BrowserModel
    @State private var reorder = ReorderState<Tab.ID>()
    let chrome: WindowChrome

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TopRow(model: model, chrome: chrome)
            AddressPill(model: model)
            FavoritesGrid(model: model)
            // Above the list, so it never scrolls away.
            NewTabRow { model.perform(CommandInvocation(.tabsNew)) }
            ScrollView {
                // A plain VStack: dragging measures every row, which a lazy stack wouldn't lay out.
                let listed = model.listedTabs
                let order = listed.map(\.id)
                VStack(spacing: 2) {
                    ForEach(Array(listed.enumerated()), id: \.element.id) { index, tab in
                        // Tabs brought over from Arc keep their folders: a header above each group.
                        if let folder = tab.folder, index == 0 || listed[index - 1].folder != folder {
                            TabFolderHeader(title: folder)
                        }
                        TabRow(
                            tab: tab,
                            state: model.state(of: tab.id),
                            isSelected: tab.id == model.tabs.selectedID,
                            isFavorite: model.isFavorite(tab.id),
                            isAgentTab: model.agent.tabs.contains(tab.id),
                            isPrivate: model.isPrivate,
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
                }
                .coordinateSpace(.named("tabs"))
            }
            .scrollIndicators(.never)
            // Koru talks to you here, at the bottom of the sidebar, never over the page.
            WhatsNewCard(model: model)
            ImportCard(model: model)
            AgentStatusBar(model: model)
            UpdateReadyBar(model: model)
            ProfileSwitcher(model: model)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(width: BrowserLayoutView.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        // Private browsing tints the sidebar, so it's clear at a glance.
        .background { if model.isPrivate { Color.indigo.opacity(0.1).ignoresSafeArea() } }
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.whatsNew)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.updateReady)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.importOffer)
    }
}

/// The row beside the window buttons, like Arc: sidebar toggle on the left, back, forward and
/// reload on the right. Its empty space drags the window; the rest of the sidebar doesn't.
private struct TopRow: View {
    let model: BrowserModel
    let chrome: WindowChrome

    var body: some View {
        let state = model.tabs.selectedID.flatMap(model.state(of:))
        let sidebarSymbol = model.settings.sidebarPosition == .leading ? "sidebar.left" : "sidebar.right"
        HStack(spacing: 2) {
            IconButton(symbol: sidebarSymbol, help: "Hide Sidebar (⌘S)") { run(.sidebarToggle) }
            Spacer()
            IconButton(symbol: "chevron.left", help: "Back", enabled: state?.canGoBack == true) { run(.pageBack) }
            IconButton(symbol: "chevron.right", help: "Forward", enabled: state?.canGoForward == true) { run(.pageForward) }
            if state?.isLoading == true {
                IconButton(symbol: "xmark", help: "Stop") { model.selectedPage?.stopLoading() }
            } else {
                IconButton(symbol: "arrow.clockwise", help: "Reload", enabled: model.tabs.selectedID != nil) { run(.pageReload) }
            }
        }
        .padding(.leading, max(0, chrome.topRowLeadingInset - 8))
        .frame(height: chrome.topRowHeight)
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }

    private func run(_ id: CommandID) { model.perform(CommandInvocation(id)) }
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
