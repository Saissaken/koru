import AppKit
import BrowserCore
import SwiftUI
import WebEngine

struct SidebarView: View {
    @Bindable var model: BrowserModel
    @State private var reorder = ReorderState<Tab.ID>()
    @Namespace private var selection
    @State private var favoritesDrop = FavoritesDrop()
    @State private var folderDrop = FolderDrop()
    @State private var pinnedReorder = ReorderState<Tab.ID>()
    @State private var pinDrop = PinDrop()
    @State private var profileDrop = ProfileDrop()
    /// Where the favorites are, or the New Tab row when there are none: the drop zone's highlight.
    @State private var favoritesZone = CGRect.zero
    @State private var newTabZone = CGRect.zero
    /// The tab list's visible height, so its empty space below the tabs can take a double-click.
    @State private var listHeight: CGFloat = 0
    let chrome: WindowChrome
    let swipe: ProfileSwipe
    /// The window this sidebar is in: it lists the profile that window shows (AR-08).
    let window: WindowState

    /// The session on screen in this window.
    private var shown: WindowContent { model.content(of: window) }

    /// On screen in a window that can be seen: shown or peeking, and the window not covered.
    private var sidebarCanBeSeen: Bool {
        chrome.isWindowVisible && (model.settings.isSidebarVisible || chrome.isSidebarPeeking)
    }

    var body: some View {
        Group {
            if model.settings.sidebarShowsIcons {
                IconSidebar(model: model, topRowHeight: chrome.topRowHeight)
                    .background { SidebarTint(model: model) }
            } else {
                fullSidebar
            }
        }
        .environment(\.browserWindow, window)
    }

    private var fullSidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            TopRow(model: model, chrome: chrome)
            AddressPill(model: model).background(AddressAnchor(chrome: chrome))
            profileContent
            // Koru talks to you here, at the bottom of the sidebar, never over the page.
            VStack(spacing: 10) {
                WhatsNewCard(model: model)
                ImportCard(model: model)
                AgentStatusBar(model: model)
                UpdateReadyBar(model: model)
                ProfileSwitcher(model: model, drop: profileDrop)
            }
            .glassContainer(spacing: 10)
            .showsProfileNameTip()
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .top)
        .coordinateSpace(.named(FavoritesDrop.space))
        .opensDroppedItems(model)
        .overlay {
            FavoritesDropOverlay(
                drop: favoritesDrop,
                favorites: shown.favorites,
                zone: shown.favorites.isEmpty && !FavoritesGrid.showsHint(for: shown) ? newTabZone : favoritesZone
            )
        }
        // Private browsing tints the sidebar, so it's clear at a glance; otherwise the profile's color does.
        .background { SidebarTint(model: model) }
        .motion(Motion.standard, value: model.whatsNew)
        .motion(Motion.standard, value: model.updateReady)
        .motion(Motion.standard, value: model.importOffer)
    }

    /// What belongs to the profile: favorites, New Tab and the tabs. A sideways swipe slides it,
    /// with the next or previous profile coming in beside it.
    private var profileContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            FavoritesGrid(model: model, drop: favoritesDrop, spins: sidebarCanBeSeen)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { favoritesZone = $0 }
            pinnedSection
            // Above the list, so it never scrolls away.
            NewTabRow(keys: model.shortcutSymbols(for: .tabsNew)) { model.perform(CommandInvocation(.tabsNew)) }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { newTabZone = $0 }
            tabList
            ArchiveSection(model: model)
        }
        .offset(x: swipe.offset)
        // An overlay, which never changes the size of what it's on: a long profile sliding in made
        // the whole sidebar as tall as its list, and the address and profiles left the window.
        .overlay(alignment: .top) {
            if let preview = swipe.preview {
                SidebarPreview(model: model, preview: preview)
                    .offset(x: swipe.offset + CGFloat(preview.side) * CGFloat(swipe.width))
            }
        }
        // Slides stay inside the sidebar; the 8 points of margin keep shadows whole. While one
        // slides, its list ends where the live one does, above the cards and the profiles.
        .mask(Rectangle().padding(.horizontal, -8).padding(.top, -40).padding(.bottom, swipe.preview == nil ? -40 : 0))
    }

    private var tabList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                tabRows
                    .frame(maxWidth: .infinity, minHeight: listHeight, alignment: .top)
                    // Double-click the empty space under the tabs for a new tab, as on Safari's tab bar.
                    // Behind the rows, so a click on a tab stays the tab's.
                    .background {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { model.perform(CommandInvocation(.tabsNew)) }
                            .accessibilityHidden(true)
                    }
            }
                .scrollIndicators(.never)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                // A tab picked from the keyboard or ⌘T scrolls into view, as little as needed.
                .onChange(of: shown.tabs.selectedID) { _, id in
                    guard let id else { return }
                    withAnimation(Motion.resolved(Motion.standard)) { proxy.scrollTo(id) }
                }
                // A new empty folder sits at the end: show it, so its name can be typed.
                .onChange(of: model.renamingFolder) { _, name in
                    guard let name else { return }
                    withAnimation(Motion.resolved(Motion.standard)) { proxy.scrollTo(TabFolderHeader.scrollID(name)) }
                }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { folderDrop.visible = $0 }
    }

    /// Pinned tabs, above the line. A tab from the list dropped on them or on the line is pinned;
    /// a pinned tab dragged below the line is unpinned. Favorites take drops only above them.
    private var pinnedSection: some View {
        let pinned = shown.pinnedTabs
        let order = pinned.map(\.id)
        let context = rowContext
        let hasEveryday = !shown.unpinnedTabs.isEmpty
        return VStack(spacing: 2) {
            ForEach(pinned) { tab in
                tabRow(tab, context, hasOtherTabs: hasEveryday, hasTabsBelow: false)
                    .id(tab.id)
                    .opacity(pinDrop.isLeaving && pinnedReorder.dragging == tab.id ? 0.6 : 1)
                    .reorderable(tab.id, in: order, state: pinnedReorder, outside: unpinning) { id, index in
                        run(.tabsPin, ["id": .string(id.uuidString), "position": .integer(index)])
                    }
                    .transition(.row)
            }
            PinLine(isTargeted: pinDrop.isTargeted, isEmpty: pinned.isEmpty,
                    cleanUp: hasEveryday ? { withAnimation(Motion.resolved(Motion.standard)) { run(.tabsCleanUp) } } : nil)
        }
        .background {
            if pinDrop.isTargeted && !pinned.isEmpty {
                RoundedRectangle(cornerRadius: CornerRadius.row + 2, style: .continuous)
                    .fill(Color.accentColor.opacity(0.1))
                    .padding(-4)
                    .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: order)
        .motion(Motion.quick, value: pinDrop.isTargeted)
        .coordinateSpace(.named("pinned"))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { zone in
            pinDrop.zone = zone
            favoritesDrop.listTop = zone.minY
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Pinned Tabs"))
    }

    /// A pinned tab dragged below the line comes back to the list; onto another profile's icon,
    /// it moves to that profile; onto another window, to that window.
    private var unpinning: OutsideDrop<Tab.ID> {
        OutsideDrop(group: "pinned", space: FavoritesDrop.space) { _, point in
            if model.windowUnderPointer() != nil {
                pinDrop.clear()
                profileDrop.clear()
                return true
            }
            if profileDrop.track(point, among: otherProfileIDs) {
                pinDrop.clear()
                return true
            }
            return pinDrop.trackLeaving(point)
        } drop: { id in
            if moveToWindowUnderPointer(id) { return true }
            if moveToDroppedProfile(id) { return true }
            guard pinDrop.finishLeaving() else { return false }
            withAnimation(Motion.resolved(Motion.standard)) { run(.tabsUnpin, ["id": .string(id.uuidString)]) }
            return true
        }
    }

    private var tabRows: some View {
        // Lazy: only rows near the screen are built, so 500 tabs cost what 30 do. Dragging fills in
        // the places of rows it never measured (`ReorderSlots`).
        let tabs = shown.tabs
        let layout = tabs.sidebarLayout(for: shown.unpinnedTabs)
        let listed = layout.tabs
        let order = listed.map(\.id)
        let context = rowContext
        let folderNames = context.folders
        return LazyVStack(spacing: 2) {
            ForEach(Array(layout.items.enumerated()), id: \.element.id) { index, item in
                let tab = item.tab
                ForEach(item.headers, id: \.folder.name) { header in
                    folderHeader(header, folders: folderNames)
                }
                tabRow(tab, context, hasOtherTabs: listed.count > 1, hasTabsBelow: index < listed.count - 1)
                    .id(tab.id)
                    // Over the favorites, the row fades: the tile under the pointer is the tab now.
                    .opacity(favoritesDrop.hover?.tab.id == tab.id ? 0.3 : 1)
                    // Tabs in a folder sit a little to the right of its header.
                    .padding(.leading, Self.indent * CGFloat(item.depth))
                    .reorderable(tab.id, in: order, state: reorder, outside: toFavorites) { id, index in
                        // A tab dropped under a folder's tab joins that folder; elsewhere it leaves.
                        let folder = tabs.folder(dropping: id, at: index, in: layout) ?? ""
                        run(.tabsMove, ["id": .string(id.uuidString), "index": .integer(tabs.storedIndex(placing: id, at: index, in: layout)),
                                        "folder": .string(folder)])
                    }
                    .transition(.row)
            }
            ForEach(layout.trailing, id: \.folder.name) { header in
                folderHeader(header, folders: folderNames)
            }
        }
        // New tabs grow in, closed tabs fade out, the rest slide to close the gap,
        // and the selection glides to the tab you picked.
        .motion(Motion.standard, value: order)
        .motion(Motion.quick, value: tabs.selectedID)
        .coordinateSpace(.named("tabs"))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Tabs"))
        // Another profile is another list: swap it whole, without animating every row out
        // and in (that made ⌃1/⌃2 cost 240 ms instead of 40).
        .id(shown.profileID)
    }

    /// What every tab row needs from the model, read once per list instead of once per row.
    struct RowContext {
        let closeKeys: String?
        let favoriteSites: FavoriteSites
        let agentTabs: Set<Tab.ID>
        let folders: [String]
        let tabSelection: TabSelection
        let containers: ContainerList
        let pickedCount: Int
        let otherProfiles: [Profile]
        let selectedID: Tab.ID?
        let isPrivate: Bool
        let pages: [Tab.ID: PageModel]
        /// Live folders by name, for the dots of their new items.
        let liveFolders: [String: LiveFolder]
    }

    var rowContext: RowContext {
        let shown = self.shown
        let tabSelection = shown.session.tabSelection
        return RowContext(
            closeKeys: model.shortcutSymbols(for: .tabsClose),
            favoriteSites: shown.favoriteSites,
            agentTabs: model.agents.activity.tabs,
            folders: shown.tabs.allFolders.map(\.name),
            tabSelection: tabSelection,
            containers: shown.session.containers,
            pickedCount: tabSelection.ids(in: shown.listedTabs.map(\.id)).count,
            // Private tabs stay in the private window.
            otherProfiles: shown.isPrivate ? [] : model.profiles.profiles.filter { $0.id != shown.profileID },
            selectedID: shown.tabs.selectedID,
            isPrivate: shown.isPrivate,
            pages: shown.session.pageModels,
            liveFolders: Dictionary(shown.tabs.liveFolders.compactMap { folder in folder.live.map { (folder.name, $0) } }, uniquingKeysWith: { first, _ in first })
        )
    }

    /// A tab's row, above the line or below it. Every action runs a command on the tab.
    func tabRow(_ tab: Tab, _ context: RowContext, hasOtherTabs: Bool, hasTabsBelow: Bool) -> TabRow {
        let id = CommandValue.string(tab.id.uuidString)
        return TabRow(
            tab: tab,
            page: context.pages[tab.id],
            isSelected: tab.id == context.selectedID,
            isFavorite: context.favoriteSites.contains(tab.url),
            isAgentTab: context.agentTabs.contains(tab.id),
            selection: selection,
            isPrivate: context.isPrivate,
            closeKeys: context.closeKeys,
            select: { run(.tabsSelect, ["id": id]) },
            close: { run(.tabsClose, ["id": id]) },
            toggleFavorite: { run(.favoritesToggle, ["id": id]) },
            command: { run($0, ["id": id]) },
            hasOtherTabs: hasOtherTabs,
            hasTabsBelow: hasTabsBelow,
            isRenaming: model.renamingTabID == tab.id,
            rename: { name in
                if let name {
                    run(.tabsRename, ["id": id, "title": .string(name)])
                } else {
                    model.endRenamingTab()
                }
            },
            folders: context.folders,
            moveToFolder: { folder in run(.tabsMoveToFolder, ["id": id, "folder": .string(folder ?? "")]) },
            picked: PickedTabs(
                isPicked: context.tabSelection.contains(tab.id), count: context.pickedCount, otherProfiles: context.otherProfiles,
                pick: { pick in run(.tabsSelect, ["id": id, (pick == .range ? "range" : "add"): .boolean(true)]) },
                run: run
            ),
            container: context.containers.container(tab.containerID),
            isNewLiveItem: tab.folder.flatMap { context.liveFolders[$0] }?.isNew(tab) ?? false
        )
    }

    func run(_ id: CommandID, _ arguments: [String: CommandValue] = [:]) {
        model.perform(CommandInvocation(id, arguments))
    }

    /// How far each folder level is indented.
    static let indent: CGFloat = 10

    /// A folder's header, one level in for each folder it's in. Tabs and folders drop on it.
    private func folderHeader(_ header: SidebarFolderHeader, folders: [String]) -> some View {
        TabFolderHeader(model: model, header: header, folders: folders)
            .folderDropTarget(header.folder.name, drop: folderDrop, model: model)
            .padding(.leading, Self.indent * CGFloat(header.depth))
            .id(TabFolderHeader.scrollID(header.folder.name))
    }

    /// The profiles a tab can be dragged to: every one but this. None in a private window.
    private var otherProfileIDs: [Profile.ID] {
        shown.isPrivate ? [] : model.profiles.profiles.map(\.id).filter { $0 != shown.profileID }
    }

    /// Moves the tab to the other window it was let go over, if any (`tabs.moveToWindow`).
    private func moveToWindowUnderPointer(_ id: Tab.ID) -> Bool {
        guard let other = model.windowUnderPointer(), let number = model.number(of: other) else { return false }
        run(.tabsMoveToWindow, ["id": .string(id.uuidString), "window": .integer(number)])
        return true
    }

    /// Moves the tab to the profile whose icon it was let go over, if any.
    private func moveToDroppedProfile(_ id: Tab.ID) -> Bool {
        guard let profile = profileDrop.finish() else { return false }
        withAnimation(Motion.resolved(Motion.standard)) {
            run(.tabsMoveToProfile, ["id": .string(id.uuidString), "profile": .string(profile.uuidString)])
        }
        return true
    }

    /// A tab dragged up out of the list lands in the favorites; dragged onto the page's edge, it
    /// joins the split view there; onto another profile's icon, it moves to that profile.
    private var toFavorites: OutsideDrop<Tab.ID> {
        OutsideDrop(group: "tabs", space: FavoritesDrop.space) { id, point in
            guard let tab = shown.tabs.tab(id) else { return false }
            // The page's edge first: past the sidebar, above the list is the page too. Then another
            // window under the pointer, which takes the tab on release.
            if chrome.trackPageDrop?(id, point) == true || model.windowUnderPointer() != nil {
                favoritesDrop.clear()
                folderDrop.clear()
                pinDrop.clear()
                profileDrop.clear()
                return true
            }
            if profileDrop.track(point, among: otherProfileIDs) {
                favoritesDrop.clear()
                folderDrop.clear()
                pinDrop.clear()
                return true
            }
            // On a folder's header: into that folder. Its own folder's header is just a place.
            if folderDrop.track(point, accepts: { $0 != tab.folder }) != nil {
                favoritesDrop.clear()
                pinDrop.clear()
                return true
            }
            // Above the line: pinned.
            if tab.url != nil, pinDrop.track(point) {
                favoritesDrop.clear()
                return true
            }
            pinDrop.clear()
            return !shown.isPrivate && favoritesDrop.track(tab, at: point, favorites: shown.favorites)
        } drop: { id in
            if moveToWindowUnderPointer(id) { return true }
            if moveToDroppedProfile(id) { return true }
            if let folder = folderDrop.finish() {
                run(.tabsMoveToFolder, ["id": .string(id.uuidString), "folder": .string(folder)])
                return true
            }
            if chrome.finishPageDrop?(id) == true { return true }
            if pinDrop.finish() {
                withAnimation(Motion.resolved(Motion.standard)) { run(.tabsPin, ["id": .string(id.uuidString)]) }
                return true
            }
            guard let index = favoritesDrop.finish(id) else { return false }
            withAnimation(Motion.resolved(Motion.standard)) {
                model.session.addFavorite(id)
                if let favorite = model.session.library.favorite(owning: id) { model.session.moveFavorite(favorite.id, to: index) }
            }
            return true
        }
    }
}

/// The row beside the window buttons, like Arc: sidebar toggle on the left, back, forward and
/// reload on the right. Its empty space drags the window; the rest of the sidebar doesn't.
/// ⌘-click Reload duplicates the tab (`tabs.duplicate`), as in Arc.
private struct TopRow: View {
    let model: BrowserModel
    let chrome: WindowChrome
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.browserWindow) private var window

    var body: some View {
        let shown = model.content(of: window)
        let state = shown.tabs.selectedID.flatMap(shown.state(of:))
        let side = model.settings.sidebarPosition.side(in: ReadingDirection(layoutDirection))
        let sidebarSymbol = side == .left ? "sidebar.left" : "sidebar.right"
        let loading = state?.isLoading == true
        HStack(spacing: 2) {
            IconButton(symbol: sidebarSymbol, help: model.settings.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar", keys: model.shortcutSymbols(for: .sidebarToggle)) { run(.sidebarToggle) }
            DownloadsIndicator(model: model)
            // No minimum: at the narrowest sidebar the buttons need every point beside the window's.
            Spacer(minLength: 0)
            HistoryButton(model: model, window: window, direction: .back, state: state)
            HistoryButton(model: model, window: window, direction: .forward, state: state)
            // One button: the arrow turns into a cross while the page loads, and back.
            IconButton(
                symbol: loading ? "xmark" : "arrow.clockwise",
                help: loading ? "Stop" : "Reload",
                keys: model.shortcutSymbols(for: loading ? .pageStop : .pageReload),
                enabled: shown.tabs.selectedID != nil
            ) {
                if loading {
                    run(.pageStop)
                } else {
                    run(NSEvent.modifierFlags.contains(.command) ? .tabsDuplicate : .pageReload)
                }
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
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: 13, weight: .medium))
                .frame(width: 26, height: 24)
        }
        .buttonStyle(SidebarButtonStyle(shape: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), hovering: hovering, enabled: enabled))
        .foregroundStyle(enabled ? .secondary : .tertiary)
        .disabled(!enabled)
        .help(keys.map { Text("\(Text(help)) (\($0))") } ?? Text(help))
        .accessibilityLabel(Text(help))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

/// Small buttons in the sidebar: a light fill under the pointer, a stronger one while pressed,
/// so a click always looks answered.
struct SidebarButtonStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    var hovering = false
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(shape.fill(.primary.opacity(fillOpacity(pressed: configuration.isPressed))))
            .contrastEdge(in: shape, strength: fillOpacity(pressed: configuration.isPressed) > 0 ? .hover : .off)
            .contentShape(shape)
            .motion(Motion.quick, value: configuration.isPressed)
    }

    private func fillOpacity(pressed: Bool) -> Double {
        guard enabled else { return 0 }
        if pressed { return 0.16 }
        return hovering ? 0.08 : 0
    }
}

struct NewTabRow: View {
    /// ⌘T, or the person's own keys, for the tooltip.
    var keys: String?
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
        .help(keys.map { Text("New Tab (\($0))") } ?? Text("New Tab"))
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

/// The wash of color behind the sidebar's glass: the profile's color, or indigo while private.
/// Light enough that text keeps its contrast; a little stronger in dark mode, where color reads weaker.
private struct SidebarTint: View {
    /// Read here, not in the sidebar's body, so a change of page color redraws only the tint.
    let model: BrowserModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.browserWindow) private var window

    private var tint: BrowserModel.SidebarColor { model.sidebarColor(isDark: colorScheme == .dark, in: window) }
    private var isPrivate: Bool { model.content(of: window).isPrivate }
    private var color: Color? { tint.color }

    private var opacity: Double {
        if isPrivate { return 0.1 }
        if tint.isPageColor { return colorScheme == .dark ? 0.3 : 0.24 }
        return colorScheme == .dark ? 0.16 : 0.12
    }

    var body: some View {
        // Always there, clear without a color, so switching profiles fades from one color to the next.
        Rectangle()
            .fill((color ?? .clear).opacity(opacity))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .motion(Motion.standard, value: tint)
    }
}
