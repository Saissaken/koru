import BrowserCore
import SwiftUI

/// Favorite sites as tiles above the tabs, like a dock for the profile.
struct FavoritesGrid: View {
    let model: BrowserModel
    /// Measures the tiles, so a tab dragged up from the list knows where it would land.
    var drop: FavoritesDrop?
    @State private var reorder = ReorderState<Favorite.ID>()
    /// On the 8 pt grid, like the rest of the sidebar.
    private static let spacing: CGFloat = 8
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: 4)

    /// Until the profile has a favorite, one dashed tile says how to add one. Not in private
    /// windows, which can't add favorites.
    static func showsHint(for model: BrowserModel) -> Bool { model.favorites.isEmpty && !model.isPrivate }

    var body: some View {
        Group { content }
            .motion(Motion.standard, value: model.favorites.isEmpty)
    }

    @ViewBuilder private var content: some View {
        if !model.favorites.isEmpty {
            let order = model.favorites.map(\.id)
            LazyVGrid(columns: columns, spacing: Self.spacing) {
                ForEach(model.favorites) { favorite in
                    let tab = favorite.tabID.flatMap { model.tabs.tab($0) }
                    FavoriteTile(
                        favorite: favorite,
                        isCurrent: model.isShowing(favorite),
                        isOpen: tab != nil,
                        isLoading: tab.flatMap { model.state(of: $0.id) }?.isLoading == true,
                        hasWaitingDialog: tab.flatMap { model.state(of: $0.id) }?.hasWaitingDialog == true,
                        open: { run(.favoritesOpen, favorite) },
                        remove: { run(.favoritesRemove, favorite) }
                    )
                    .reorderable(favorite.id, in: order, state: reorder, space: "favorites") { id, index in
                        model.perform(CommandInvocation(.favoritesMove, ["id": .string(id.uuidString), "index": .integer(index)]))
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { drop?.tiles[favorite.id] = $0 }
                    .transition(.tile)
                }
            }
            .coordinateSpace(.named("favorites"))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Favorites"))
            .motion(Motion.standard, value: order)
            .glassContainer(spacing: Self.spacing)
        } else if Self.showsHint(for: model) {
            FavoritesHint(keys: model.shortcutSymbols(for: .favoritesToggle)) { model.perform(CommandInvocation(.favoritesToggle)) }
                .transition(.tile)
        }
    }

    private func run(_ id: CommandID, _ favorite: Favorite) {
        model.perform(CommandInvocation(id, ["id": .string(favorite.id.uuidString)]))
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
    let isCurrent: Bool
    /// Its tab is open (awake or asleep): a dot under the icon, like an app running in the Dock.
    let isOpen: Bool
    let isLoading: Bool
    let hasWaitingDialog: Bool
    let open: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        // A tap, not a Button, so letting go after a drag never opens the site.
        icon
            .frame(width: 20, height: 20)
            .motion(Motion.quick, value: isLoading)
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
            .help(tooltip)
            .onHover { hovering = $0 }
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
        if isLoading {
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
