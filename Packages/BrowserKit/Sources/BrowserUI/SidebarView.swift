import AppKit
import BrowserCore
import SwiftUI
import WebEngine

struct SidebarView: View {
    @Bindable var model: BrowserModel
    @Namespace private var selection
    @State var profileDrop = ProfileDrop()
    /// The tab list's visible height, so its empty space below the tabs can take a double-click.
    @State var listHeight: CGFloat = 0
    /// The height the favorites, the pinned tabs and the tabs share.
    @State var contentHeight: CGFloat = 600
    /// The Archive's height while there is one: more when it's open.
    @State var archiveHeight: CGFloat = 28
    @Environment(\.layoutDirection) var layoutDirection
    let chrome: WindowChrome
    let swipe: ProfileSwipe
    /// The window this sidebar is in: it lists the profile that window shows (AR-08).
    let window: WindowState

    /// The session on screen in this window.
    var shown: WindowContent { model.content(of: window) }
    /// A tab or favorite on its way to another place.
    var drag: SidebarDrag { chrome.sidebarDrag }

    /// On screen in a window that can be seen: shown or peeking, and the window not covered.
    private var sidebarCanBeSeen: Bool {
        chrome.isWindowVisible && (model.settings.isSidebarVisible || chrome.isSidebarPeeking)
    }

    var body: some View {
        Group {
            if model.settings.sidebarShowsIcons {
                IconSidebar(model: model, topRowHeight: chrome.topRowHeight, content: drag.showing(liveContent), source: dragSource)
                    .background { SidebarTint(model: model) }
            } else {
                fullSidebar
            }
        }
        .hostsSidebarDrags(drag)
        #if DEBUG
        .onAppear { drag.expectedFrame = { dragContext.frame($0, $1) } }
        #endif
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
        }
        // Over everything in the sidebar: no tile or row covers a label, and it never leaves the sidebar.
        .showsHoverTip()
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .top)
        .opensDroppedItems(model)
        // Private browsing tints the sidebar, so it's clear at a glance; otherwise the profile's color does.
        .background { SidebarTint(model: model) }
        .motion(Motion.standard, value: model.whatsNew)
        .motion(Motion.standard, value: model.updateReady)
        .motion(Motion.standard, value: model.importOffer)
    }

    /// What belongs to the profile: favorites, New Tab and the tabs. A sideways swipe slides it,
    /// with the next or previous profile coming in beside it.
    private var profileContent: some View {
        // While something is dragged, the sidebar as it will be after the drop.
        let content = drag.showing(liveContent)
        let everyday = content.layout(.tabs)
        return VStack(alignment: .leading, spacing: PinnedRoom.gap) {
            FavoritesGrid(model: model, favorites: content.favorites, dragSource: dragSource, spins: sidebarCanBeSeen)
            // Its height first, up to its share; the list below takes what's left.
            pinnedSection(content, everyday: PinnedRoom.height(of: everyday.rows)).layoutPriority(1)
            // Above the list, so it never scrolls away.
            NewTabRow(keys: model.shortcutSymbols(for: .tabsNew)) { model.perform(CommandInvocation(.tabsNew)) }
            tabList(everyday)
            ArchiveSection(model: model)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { archiveHeight = $0 }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SidebarDrag.space)) } action: { frame in
            contentHeight = frame.height
            drag.contentFrame = frame
        }
        .offset(x: swipe.offset)
        // An overlay, which never changes the size of what it's on: a long profile sliding in made
        // the whole sidebar as tall as its list, and the address and profiles left the window.
        .overlay(alignment: .top) {
            if let preview = swipe.preview {
                SidebarPreview(model: model, preview: preview, height: contentHeight, archiveHeight: archiveHeight)
                    .offset(x: swipe.offset + CGFloat(preview.side) * CGFloat(swipe.width))
            }
        }
        // Slides stay inside the sidebar; the 8 points of margin keep shadows whole. While one
        // slides, its list ends where the live one does, above the cards and the profiles.
        .mask(Rectangle().padding(.horizontal, -8).padding(.top, -40).padding(.bottom, swipe.preview == nil ? -40 : 0))
    }

    private func tabList(_ layout: SidebarLayout) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                tabRows(layout)
                    .frame(maxWidth: .infinity, minHeight: max(0, listHeight - ListFade.height), alignment: .top)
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
                // The last row can scroll clear of the fade.
                .contentMargins(.bottom, ListFade.height, for: .scrollContent)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                .modifier(ListFade())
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
    }

    private func tabRows(_ layout: SidebarLayout) -> some View {
        // Lazy: only rows near the screen are built, so 500 tabs cost what 30 do. Dragging works
        // out the places of the others (`SidebarGeometry`).
        let tabs = shown.tabs
        let listed = layout.tabs
        let order = listed.map(\.id)
        let context = rowContext
        let folderNames = context.folders
        return LazyVStack(spacing: 0) {
            // One flat list: a header keeps its identity when it moves from a tab's row to the end.
            ForEach(layout.rows) { row in
                switch row {
                case .folder(let header):
                    folderHeader(header, folders: folderNames).sidebarRowGap()
                case let .tab(tab, index, depth):
                    tabRow(tab, context, hasOtherTabs: listed.count > 1, hasTabsBelow: index < listed.count - 1)
                        .id(tab.id)
                        .sidebarDraggable(tab.id, in: order, radius: CornerRadius.row, source: dragSource) { id, index in
                            // A tab dropped under a folder's tab joins that folder; elsewhere it leaves.
                            let folder = tabs.folder(dropping: id, at: index, in: layout) ?? ""
                            run(.tabsMove, ["id": .string(id.uuidString), "index": .integer(tabs.storedIndex(placing: id, at: index, in: layout)),
                                            "folder": .string(folder)])
                        }
                        // Tabs in a folder sit a little to the right of its header.
                        .padding(.leading, SidebarMetrics.indent * CGFloat(depth))
                        .sidebarRowGap()
                        .transition(.row)
                }
            }
        }
        .padding(.bottom, -SidebarMetrics.rowSpacing)
        // New tabs grow in, closed tabs fade out, the rest slide to close the gap,
        // and the selection glides to the tab you picked.
        .motion(Motion.standard, value: order)
        .motion(Motion.quick, value: tabs.selectedID)
        .background { SidebarAnchor { drag.tabRows = $0 } }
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

    /// A folder's header, one level in for each folder it's in. It drags with everything in it, and
    /// lights up when something would go in it while it's collapsed.
    func folderHeader(_ header: SidebarFolderHeader, folders: [String]) -> some View {
        TabFolderHeader(model: model, header: header, folders: folders)
            .background(
                RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                    .fill(Color.accentColor.opacity(drag.folderTarget == header.folder.name ? 0.2 : 0))
            )
            .motion(Motion.quick, value: drag.folderTarget == header.folder.name)
            .sidebarDraggable(folder: header.folder.name, isRenaming: model.renamingFolder == header.folder.name, source: dragSource)
            .padding(.leading, SidebarMetrics.indent * CGFloat(header.depth))
            .id(TabFolderHeader.scrollID(header.folder.name))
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
