import BrowserCore
import SwiftUI
import WebEngine

struct SidebarView: View {
    @Bindable var model: BrowserModel
    @State private var reorder = ReorderState<Tab.ID>()
    @Namespace private var selection
    @State private var favoritesDrop = FavoritesDrop()
    /// Where the favorites are, or the New Tab row when there are none: the drop zone's highlight.
    @State private var favoritesZone = CGRect.zero
    @State private var newTabZone = CGRect.zero
    let chrome: WindowChrome
    let swipe: ProfileSwipe

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TopRow(model: model, chrome: chrome)
            AddressPill(model: model)
            profileContent
            // Koru talks to you here, at the bottom of the sidebar, never over the page.
            VStack(spacing: 10) {
                WhatsNewCard(model: model)
                ImportCard(model: model)
                AgentStatusBar(model: model)
                UpdateReadyBar(model: model)
                ProfileSwitcher(model: model)
            }
            .glassContainer(spacing: 10)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(width: BrowserLayoutView.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .coordinateSpace(.named(FavoritesDrop.space))
        .overlay {
            FavoritesDropOverlay(
                drop: favoritesDrop,
                favorites: model.favorites,
                zone: model.favorites.isEmpty ? newTabZone : favoritesZone
            )
        }
        // Private browsing tints the sidebar, so it's clear at a glance.
        .background { if model.isPrivate { Color.indigo.opacity(0.1).ignoresSafeArea() } }
        .motion(Motion.standard, value: model.whatsNew)
        .motion(Motion.standard, value: model.updateReady)
        .motion(Motion.standard, value: model.importOffer)
    }

    /// What belongs to the profile: favorites, New Tab and the tabs. A sideways swipe slides it,
    /// with the next or previous profile coming in beside it.
    private var profileContent: some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                FavoritesGrid(model: model, drop: favoritesDrop)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { favoritesZone = $0 }
                // Above the list, so it never scrolls away.
                NewTabRow { model.perform(CommandInvocation(.tabsNew)) }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { newTabZone = $0 }
                tabList
            }
            .offset(x: swipe.offset)
            if let preview = swipe.preview {
                SidebarPreview(preview: preview)
                    .offset(x: swipe.offset + CGFloat(preview.side) * BrowserLayoutView.sidebarWidth)
            }
        }
        // Slides stay inside the sidebar; the 8 points of margin keep shadows whole.
        .mask(Rectangle().padding(.horizontal, -8).padding(.vertical, -40))
    }

    private var tabList: some View {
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
                        selection: selection,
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
                    // Over the favorites, the row fades: the tile under the pointer is the tab now.
                    .opacity(favoritesDrop.hover?.tab.id == tab.id ? 0.3 : 1)
                    .reorderable(tab.id, in: order, state: reorder, outside: toFavorites) { id, index in
                        model.moveListedTab(id, to: index)
                    }
                    .transition(.row)
                }
            }
            // New tabs grow in, closed tabs fade out, the rest slide to close the gap,
            // and the selection glides to the tab you picked.
            .motion(Motion.standard, value: order)
            .motion(Motion.quick, value: model.tabs.selectedID)
            .coordinateSpace(.named("tabs"))
            // Another profile is another list: swap it whole, without animating every row out
            // and in (that made ⌃1/⌃2 cost 240 ms instead of 40).
            .id(model.profiles.activeID)
        }
        .scrollIndicators(.never)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(FavoritesDrop.space)).minY } action: { favoritesDrop.listTop = $0 }
    }

    /// A tab dragged up out of the list lands in the favorites.
    private var toFavorites: OutsideDrop<Tab.ID> {
        OutsideDrop(group: "tabs", space: FavoritesDrop.space) { id, point in
            guard !model.isPrivate, let tab = model.tabs.tab(id) else { return false }
            return favoritesDrop.track(tab, at: point, favorites: model.favorites)
        } drop: { id in
            guard let index = favoritesDrop.finish(id) else { return false }
            withAnimation(.snappy(duration: 0.24)) {
                model.addFavorite(id)
                if let favorite = model.favorite(owning: id) { model.moveFavorite(favorite.id, to: index) }
            }
            return true
        }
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
            IconButton(symbol: sidebarSymbol, help: model.settings.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar", keys: model.shortcutSymbols(for: .sidebarToggle)) { run(.sidebarToggle) }
            Spacer()
            IconButton(symbol: "chevron.left", help: "Back", keys: model.shortcutSymbols(for: .pageBack), enabled: state?.canGoBack == true) { run(.pageBack) }
            IconButton(symbol: "chevron.right", help: "Forward", keys: model.shortcutSymbols(for: .pageForward), enabled: state?.canGoForward == true) { run(.pageForward) }
            if state?.isLoading == true {
                IconButton(symbol: "xmark", help: "Stop") { model.selectedPage?.stopLoading() }
            } else {
                IconButton(symbol: "arrow.clockwise", help: "Reload", keys: model.shortcutSymbols(for: .pageReload), enabled: model.tabs.selectedID != nil) { run(.pageReload) }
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
    /// The command's current keys, like ⌘S, read from Shortcuts so the tooltip follows a rebinding.
    var keys: String?
    var enabled = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.primary.opacity(hovering && enabled ? 0.08 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? .secondary : .tertiary)
        .disabled(!enabled)
        .help(keys.map { Text("\(Text(help)) (\($0))") } ?? Text(help))
        .accessibilityLabel(Text(help))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

struct NewTabRow: View {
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
            .background { RowHighlight(isSelected: false, hovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}
