import BrowserCore
import SwiftUI

/// Favorite sites as tiles above the tabs, like a dock for the profile. A favorite dragged down
/// into the tabs stops being one and its tab takes the place it's dropped on (`SidebarDrag`).
struct FavoritesGrid: View {
    let model: BrowserModel
    /// The favorites to show: while something is dragged, the ones there will be after the drop.
    let favorites: [Favorite]
    let drag: SidebarDrag
    let dragContext: () -> SidebarDrag.Context
    /// False while the sidebar can't be seen (hidden, or its window covered): loading tiles keep
    /// their icon instead of a spinner that would turn for nobody.
    var spins = true
    /// On the 8 pt grid, like the rest of the sidebar.
    private static let spacing: CGFloat = SidebarMetrics.tileSpacing
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: SidebarMetrics.columns)

    @Environment(\.browserWindow) private var window

    var body: some View {
        Group { content }
            .motion(Motion.standard, value: favorites.isEmpty)
    }

    @ViewBuilder private var content: some View {
        let shown = model.content(of: window)
        if !favorites.isEmpty {
            let order = favorites.map(\.id)
            LazyVGrid(columns: columns, spacing: Self.spacing) {
                ForEach(favorites) { favorite in
                    let tab = favorite.tabID.flatMap { shown.tabs.tab($0) }
                    FavoriteTile(
                        favorite: favorite,
                        isCurrent: shown.isShowing(favorite),
                        isOpen: tab != nil,
                        isLoading: tab.flatMap { shown.state(of: $0.id) }?.isLoading == true,
                        spins: spins,
                        hasWaitingDialog: tab.flatMap { shown.state(of: $0.id) }?.hasWaitingDialog == true,
                        open: { run(.favoritesOpen, favorite) },
                        remove: { run(.favoritesRemove, favorite) }
                    )
                    .draggable(favorite.id, in: order, drag: drag, radius: CornerRadius.tile, context: dragContext) { id, index in
                        model.perform(CommandInvocation(.favoritesMove, ["id": .string(id.uuidString), "index": .integer(index)]))
                    }
                    .transition(.tile)
                }
            }
            // No name over a tile being dragged.
            .transformPreference(HoverTipKey.self) { [isDragging = drag.item != nil] tip in
                if isDragging { tip = nil }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Favorites"))
            .motion(Motion.standard, value: order)
            .glassContainer(spacing: Self.spacing)
        } else if !shown.isPrivate {
            // Until the profile has a favorite, one dashed tile says how to add one. Not in private
            // windows, which can't add favorites.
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
            .frame(height: SidebarMetrics.hintHeight)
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
    /// The middle of the tile's top edge, where its label goes.
    @State private var top = CGPoint.zero

    var body: some View {
        // A tap, not a Button, so letting go after a drag never opens the site.
        icon
            .frame(width: 20, height: 20)
            .motion(Motion.quick, value: isLoading && spins)
            .frame(maxWidth: .infinity)
            .frame(height: SidebarMetrics.tileHeight)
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
            .onHover { hovering = $0 }
            .onGeometryChange(for: CGPoint.self) { proxy in
                let frame = proxy.frame(in: .named(HoverTip.space))
                return CGPoint(x: frame.midX, y: frame.minY)
            } action: { top = $0 }
            // Its title and site, on the sidebar's label (`HoverTip`).
            .preference(key: HoverTipKey.self, value: hovering ? HoverTip(name: tooltip, keys: nil, top: top) : nil)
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
