import BrowserCore
import SwiftUI

/// Dragging a tab up out of the list and onto the favorites makes it a favorite, like Arc.
///
/// As soon as the pointer leaves the top of the list the favorites light up, the tab turns into a
/// tile under the pointer, and a caret shows where it will land. Letting go there adds it.
@MainActor
@Observable
final class FavoritesDrop {
    struct Hover: Equatable {
        let tab: Tab
        let point: CGPoint
        /// Where among the favorites it would land.
        let index: Int
    }

    /// The space the sidebar measures the drop in.
    static let space = "sidebar"

    private(set) var hover: Hover?

    /// The top of the tab list; anything above it is the drop target. In `space`.
    @ObservationIgnored var listTop: CGFloat = 0
    /// Each favorite tile, in `space`.
    @ObservationIgnored var tiles: [Favorite.ID: CGRect] = [:]

    /// Whether `point` puts `tab` over the favorites; updates the highlight.
    func track(_ tab: Tab, at point: CGPoint, favorites: [Favorite]) -> Bool {
        let accepts = tab.url != nil && favorites.count < ProfileLibrary.maxFavorites
            && !favorites.contains { $0.matches(tab.url) }
        guard accepts, point.y < listTop else {
            clear()
            return false
        }
        let index = Self.insertionIndex(of: point, in: favorites.compactMap { tiles[$0.id] })
        if hover == nil {
            // Crossing into another section of the sidebar: a firmer tick than a new place.
            Haptics.tap(.levelChange)
            withAnimation(.snappy(duration: 0.18)) { hover = Hover(tab: tab, point: point, index: index) }
        } else {
            if hover?.index != index { Haptics.tap(.alignment) }
            // The tile stays under the pointer; only the caret slides.
            hover = Hover(tab: tab, point: point, index: index)
        }
        return true
    }

    /// Not over the favorites any more, like when the page took the drag.
    func clear() {
        if hover != nil { withAnimation(.snappy(duration: 0.18)) { hover = nil } }
    }

    /// Ends the drag. Returns where to add the tab when it was let go over the favorites.
    func finish(_ id: Tab.ID) -> Int? {
        guard let hover, hover.tab.id == id else { return nil }
        withAnimation(.snappy(duration: 0.2)) { self.hover = nil }
        return hover.index
    }

    /// The gap nearest the pointer: before the closest tile, or after it past its middle.
    static func insertionIndex(of point: CGPoint, in tiles: [CGRect]) -> Int {
        guard let nearest = tiles.indices.min(by: {
            hypot(tiles[$0].midX - point.x, tiles[$0].midY - point.y) < hypot(tiles[$1].midX - point.x, tiles[$1].midY - point.y)
        }) else { return 0 }
        return point.x > tiles[nearest].midX ? nearest + 1 : nearest
    }
}

/// What the sidebar draws over itself while a tab is over the favorites.
struct FavoritesDropOverlay: View {
    let drop: FavoritesDrop
    let favorites: [Favorite]
    /// Where the favorites are, or where they'd be when there are none yet. In the sidebar's space.
    let zone: CGRect

    var body: some View {
        if let hover = drop.hover {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: CornerRadius.tile + 2, style: .continuous)
                    .fill(Color.accentColor.opacity(0.1))
                    .overlay {
                        RoundedRectangle(cornerRadius: CornerRadius.tile + 2, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: favorites.isEmpty ? [4, 3] : []))
                    }
                    .overlay {
                        if favorites.isEmpty {
                            Label("Add to Favorites", systemImage: "star")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .frame(width: zone.width + 8, height: zone.height + 8)
                    .position(x: zone.midX, y: zone.midY)
                    .transition(.opacity)
                if let caret = caret(at: hover.index) {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: 3, height: caret.height)
                        .position(x: caret.midX, y: caret.midY)
                        .animation(.snappy(duration: 0.16), value: hover.index)
                }
                // The tab becomes a tile under the pointer.
                FaviconView(url: hover.tab.url, size: 20)
                    .frame(width: 44, height: 44)
                    .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .position(hover.point)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    private func caret(at index: Int) -> CGRect? {
        let frames = favorites.compactMap { drop.tiles[$0.id] }
        guard !frames.isEmpty else { return nil }
        if index < frames.count {
            let tile = frames[index]
            return CGRect(x: tile.minX - 4, y: tile.minY, width: 0, height: tile.height)
        }
        let last = frames[frames.count - 1]
        return CGRect(x: last.maxX + 4, y: last.minY, width: 0, height: last.height)
    }
}
