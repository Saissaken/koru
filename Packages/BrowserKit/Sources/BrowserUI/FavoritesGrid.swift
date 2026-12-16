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

    var body: some View {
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
            .motion(Motion.standard, value: order)
            .glassContainer(spacing: Self.spacing)
        }
    }

    private func run(_ id: CommandID, _ favorite: Favorite) {
        model.perform(CommandInvocation(id, ["id": .string(favorite.id.uuidString)]))
    }
}

private struct FavoriteTile: View {
    let favorite: Favorite
    let isCurrent: Bool
    /// Its tab is open (awake or asleep): a dot under the icon, like an app running in the Dock.
    let isOpen: Bool
    let isLoading: Bool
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
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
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
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return String(localized: "\(favorite.title) — \(site)")
    }

    private var accessibilityState: String {
        if isLoading { return String(localized: "Loading") }
        return isOpen ? String(localized: "Open") : ""
    }
}
