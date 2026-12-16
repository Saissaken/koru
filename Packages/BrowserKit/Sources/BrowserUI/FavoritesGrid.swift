import BrowserCore
import SwiftUI

/// Favorite sites as tiles above the tabs, like a dock for the profile.
struct FavoritesGrid: View {
    let model: BrowserModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        if !model.favorites.isEmpty {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(model.favorites) { favorite in
                    FavoriteTile(
                        favorite: favorite,
                        isCurrent: favorite.matches(model.tabs.selected?.url),
                        open: { model.openFavorite(favorite) },
                        remove: { model.removeFavorite(favorite.id) }
                    )
                }
            }
        }
    }
}

private struct FavoriteTile: View {
    let favorite: Favorite
    let isCurrent: Bool
    let open: () -> Void
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            FaviconView(url: favorite.url, size: 20)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .controlGlass(
                    in: RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous),
                    // The open favorite is tinted with the accent color, so it stands out on glass too.
                    tint: isCurrent ? .accentColor.opacity(0.35) : nil,
                    fallback: isCurrent ? AnyShapeStyle(.background.opacity(0.85)) : AnyShapeStyle(.primary.opacity(hovering ? 0.1 : 0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(favorite.title)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Remove from Favorites", action: remove)
        }
        .accessibilityLabel(favorite.title)
    }
}
