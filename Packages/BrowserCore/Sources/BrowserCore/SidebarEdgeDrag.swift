import Foundation

/// Where dragging the sidebar's edge lands: a width, folded to a column of icons when dragged
/// past its narrowest width, and hidden when dragged on past the icons. Pure, so it's tested on Linux.
public enum SidebarEdgeDrag {
    public enum Result: Equatable, Sendable {
        case width(Double)
        case icons
        case hidden
    }

    /// The folded sidebar: room for a site icon and the window buttons above it.
    public static let iconsWidth = 84.0
    /// Narrower than this folds to icons.
    public static let foldBelow = 140.0
    /// Narrower than this, on letting go, hides the sidebar.
    public static let hideBelow = 36.0

    /// What a drag that would make the sidebar `proposed` points wide shows.
    public static func result(for proposed: Double) -> Result {
        guard proposed.isFinite else { return .width(BrowserSettings.defaultSidebarWidth) }
        if proposed < hideBelow { return .hidden }
        if proposed < foldBelow { return .icons }
        return .width(BrowserSettings.clampedSidebarWidth(proposed))
    }
}
