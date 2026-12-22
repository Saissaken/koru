import BrowserCore
import SwiftUI

/// Favorite sites as tiles above the tabs, like a dock for the profile. A favorite dragged down out
/// of the grid, into the tabs, stops being one and its tab goes back to the list, like Arc.
struct FavoritesGrid: View {
    let model: BrowserModel
    /// Measures the tiles, so a tab dragged up from the list knows where it would land.
    var drop: FavoritesDrop?
    /// False while the sidebar can't be seen (hidden, or its window covered): loading tiles keep
    /// their icon instead of a spinner that would turn for nobody.
    var spins = true
    @State private var reorder = ReorderState<Favorite.ID>()
    /// The grid, in the sidebar's space: a favorite let go below it is removed.
    @State private var gridFrame = CGRect.zero
    /// The favorite dragged below the grid, so letting go removes it.
    @State private var removing: Favorite.ID?
    /// On the 8 pt grid, like the rest of the sidebar.
    private static let spacing: CGFloat = 8
    private static let columnCount = 4
    /// How far below the grid a favorite has to go before letting go removes it.
    private static let removeMargin: CGFloat = 12
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: Self.columnCount)

    /// Until the profile has a favorite, one dashed tile says how to add one. Not in private
    /// windows, which can't add favorites.
    static func showsHint(for shown: WindowContent) -> Bool { shown.favorites.isEmpty && !shown.isPrivate }

    @Environment(\.browserWindow) private var window

    var body: some View {
        Group { content }
            .motion(Motion.standard, value: model.content(of: window).favorites.isEmpty)
    }

    @ViewBuilder private var content: some View {
        let shown = model.content(of: window)
        if !shown.favorites.isEmpty {
            let order = shown.favorites.map(\.id)
            LazyVGrid(columns: columns, spacing: Self.spacing) {
                ForEach(Array(shown.favorites.enumerated()), id: \.element.id) { index, favorite in
                    let tab = favorite.tabID.flatMap { shown.tabs.tab($0) }
                    FavoriteTile(
                        favorite: favorite,
                        column: TileColumn(index % Self.columnCount, of: Self.columnCount),
                        showsTitleOnHover: reorder.dragging == nil,
                        isCurrent: shown.isShowing(favorite),
                        isOpen: tab != nil,
                        isLoading: tab.flatMap { shown.state(of: $0.id) }?.isLoading == true,
                        spins: spins,
                        hasWaitingDialog: tab.flatMap { shown.state(of: $0.id) }?.hasWaitingDialog == true,
                        open: { run(.favoritesOpen, favorite) },
                        remove: { run(.favoritesRemove, favorite) }
                    )
                    .opacity(removing == favorite.id ? 0.6 : 1)
                    .reorderable(favorite.id, in: order, state: reorder, outside: removal) { id, index in
                        model.perform(CommandInvocation(.favoritesMove, ["id": .string(id.uuidString), "index": .integer(index)]))
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { drop?.tiles[favorite.id] = $0 }
                    .transition(.tile)
                }
            }
            .coordinateSpace(.named("favorites"))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { gridFrame = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Favorites"))
            .motion(Motion.standard, value: order)
            .glassContainer(spacing: Self.spacing)
        } else if Self.showsHint(for: shown) {
            FavoritesHint(keys: model.shortcutSymbols(for: .favoritesToggle)) { model.perform(CommandInvocation(.favoritesToggle)) }
                .transition(.tile)
        }
    }

    private func run(_ id: CommandID, _ favorite: Favorite) {
        run(id, favorite.id)
    }

    private func run(_ id: CommandID, _ favorite: Favorite.ID) {
        model.perform(CommandInvocation(id, ["id": .string(favorite.uuidString)]))
    }

    /// A favorite dragged down below the grid fades; letting go there removes it
    /// (`favorites.remove`) and its tab goes back to the list.
    private var removal: OutsideDrop<Favorite.ID> {
        OutsideDrop(group: "favorites", space: FavoritesDrop.space) { id, point in
            let out = point.y > gridFrame.maxY + Self.removeMargin
            let next = out ? id : nil
            if next != removing {
                if out { Haptics.tap(.levelChange) }
                removing = next
            }
            return out
        } drop: { id in
            guard removing == id else { return false }
            removing = nil
            withAnimation(Motion.resolved(Motion.standard)) { run(.favoritesRemove, id) }
            return true
        }
    }
}

/// Where a tile sits in its row, so its title can open toward the middle of the sidebar instead
/// of past its edge.
struct TileColumn {
    let alignment: Alignment

    init(_ column: Int, of count: Int) {
        if column == 0 {
            alignment = .topLeading
        } else if column == count - 1 {
            alignment = .topTrailing
        } else {
            alignment = .top
        }
    }
}

/// The empty favorites: drag a tab here, or press ⌘D. A click adds the current tab, like ⌘D.
private struct FavoritesHint: View {
    let keys: String?
    let add: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: add) {
            HStack(spacing: 6) {
                Image(systemName: "star")
                Text("Drag a tab here")
                if let keys {
                    Text(keys).foregroundStyle(.tertiary)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background {
                RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous)
                    .fill(.primary.opacity(hovering ? 0.06 : 0))
            }
            .overlay {
                RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
        .help(Text("Add the current tab to Favorites"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Add to Favorites"))
        .accessibilityHint(Text("Drag a tab here to make it a favorite."))
        .accessibilityAddTraits(.isButton)
    }
}

private struct FavoriteTile: View {
    let favorite: Favorite
    let column: TileColumn
    /// False while a favorite is being dragged: the title would follow it around.
    let showsTitleOnHover: Bool
    let isCurrent: Bool
    /// Its tab is open (awake or asleep): a dot under the icon, like an app running in the Dock.
    let isOpen: Bool
    let isLoading: Bool
    /// Whether a loading tile shows a spinner; off while nobody can see it.
    let spins: Bool
    let hasWaitingDialog: Bool
    let open: () -> Void
    let remove: () -> Void
    @State private var hovering = false
    /// The title shows above the tile shortly after the pointer stops on it, sooner than a tooltip.
    @State private var showsTitle = false
    @State private var titleDelay: Task<Void, Never>?
    private static let titleAfter = Duration.milliseconds(300)

    var body: some View {
        // A tap, not a Button, so letting go after a drag never opens the site.
        icon
            .frame(width: 20, height: 20)
            .motion(Motion.quick, value: isLoading && spins)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .overlay(alignment: .bottom) {
                if isOpen {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 4, height: 4)
                        .padding(.bottom, 4)
                        .transition(.opacity)
                }
            }
            .motion(Motion.quick, value: isOpen)
            .controlGlass(
                in: RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous),
                // The open favorite is tinted with the accent color, so it stands out on glass too.
                tint: isCurrent ? .accentColor.opacity(0.35) : nil,
                fallback: isCurrent ? AnyShapeStyle(.background.opacity(0.85)) : AnyShapeStyle(.primary.opacity(hovering ? 0.1 : 0.06))
            )
            .overlay(alignment: .topTrailing) {
                if hasWaitingDialog { WaitingDialogDot().padding(5) }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            // Full Keyboard Access: Return or Space opens it, Delete removes it.
            .activatesFromKeyboard(radius: CornerRadius.tile, activate: open, delete: remove)
            .overlay(alignment: column.alignment) {
                if showsTitle && showsTitleOnHover { title }
            }
            .motion(Motion.quick, value: showsTitle)
            .onHover(perform: hover)
            .contextMenu {
                Button("Remove from Favorites", action: remove)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(favorite.title)
            .accessibilityValue(accessibilityState)
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, open)
            .accessibilityAction(named: Text("Remove from Favorites"), remove)
    }

    @ViewBuilder private var icon: some View {
        if isLoading && spins {
            ProgressView().controlSize(.small).transition(.opacity)
        } else {
            FaviconView(url: favorite.url, size: 20).transition(.opacity)
        }
    }

    /// The title in a small capsule above the tile, as wide as it needs up to `maxTitleWidth`.
    private var title: some View {
        Text(tooltip)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.regularMaterial, in: Capsule())
            .frame(width: Self.maxTitleWidth, alignment: Alignment(horizontal: column.alignment.horizontal, vertical: .center))
            // Its bottom sits 4 points above the tile's top.
            .alignmentGuide(.top) { $0[.bottom] + 4 }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
    }

    private static let maxTitleWidth: CGFloat = 160

    private func hover(_ inside: Bool) {
        hovering = inside
        titleDelay?.cancel()
        guard inside else {
            showsTitle = false
            return
        }
        titleDelay = Task {
            try? await Task.sleep(for: Self.titleAfter)
            if !Task.isCancelled { showsTitle = true }
        }
    }

    /// "Title — host", so two favorites on one site can be told apart.
    private var tooltip: String {
        guard let host = favorite.url.host, !host.isEmpty else { return favorite.title }
        let site = HostName.withoutWWW(host)
        return String(localized: "\(favorite.title) — \(site)")
    }

    private var accessibilityState: String {
        if hasWaitingDialog { return String(localized: "Has a message") }
        if isLoading { return String(localized: "Loading") }
        return isOpen ? String(localized: "Open") : ""
    }
}
