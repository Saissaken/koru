import BrowserCore
import SwiftUI

/// Favorite sites as tiles above the tabs, like a dock for the profile.
struct FavoritesGrid: View {
    let model: BrowserModel
    @State private var reorder = ReorderState<Favorite.ID>()
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        if !model.favorites.isEmpty {
            let order = model.favorites.map(\.id)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(model.favorites) { favorite in
                    FavoriteTile(
                        favorite: favorite,
                        isCurrent: model.isShowing(favorite),
                        hasWaitingDialog: favorite.tabID.flatMap(model.state(of:))?.hasWaitingDialog == true,
                        open: { model.openFavorite(favorite) },
                        remove: { model.removeFavorite(favorite.id) }
                    )
                    .reorderable(favorite.id, in: order, state: reorder, space: "favorites") { id, index in
                        model.moveFavorite(id, to: index)
                    }
                }
            }
            .coordinateSpace(.named("favorites"))
        }
    }
}

private struct FavoriteTile: View {
    let favorite: Favorite
    let isCurrent: Bool
    let hasWaitingDialog: Bool
    let open: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        // A tap, not a Button, so letting go after a drag never opens the site.
        FaviconView(url: favorite.url, size: 20)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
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
            .help(favorite.title)
            .onHover { hovering = $0 }
            .contextMenu {
                Button("Remove from Favorites", action: remove)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(favorite.title)
            .accessibilityValue(hasWaitingDialog ? Text("Has a message") : Text(verbatim: ""))
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, open)
    }
}
