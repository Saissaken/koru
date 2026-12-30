import Foundation

/// How the pinned tabs and the tabs below the line share the sidebar's height.
public enum SidebarRoom {
    /// The height the pinned tabs get, out of `free` for both lists.
    ///
    /// Neither list scrolls while both fit. When they don't, a list shorter than half shows whole
    /// and the other one takes the rest; two long lists get half each.
    public static func pinned(needs pinned: Double, everyday: Double, free: Double) -> Double {
        let free = max(0, free)
        return min(max(0, pinned), max(free / 2, free - max(0, everyday)))
    }
}
