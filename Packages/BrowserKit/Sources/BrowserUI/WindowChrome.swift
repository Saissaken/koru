import AppKit
import BrowserCore
import Observation

/// Where the window buttons are, so the sidebar's top row lines up with them, the way Arc does.
/// The window controller measures; the sidebar reads.
@MainActor
@Observable
final class WindowChrome {
    /// Distance from the top of the window to the middle of the window buttons.
    var buttonsMidY: CGFloat = 14
    /// Right edge of the zoom button, measured from the sidebar's left edge.
    var buttonsTrailing: CGFloat = 70
    var isFullScreen = false
    /// The hidden sidebar is showing over the page because the pointer reached the window's edge.
    var isSidebarPeeking = false
    /// The window can be seen: not covered by other windows, minimized or on another Space.
    var isWindowVisible = true
    /// A tab dragged out of the sidebar, at a point in the sidebar's coordinates: whether it's over
    /// the page's edge, where dropping it adds it to the split. The window's layout sets it.
    @ObservationIgnored var trackPageDrop: ((Tab.ID, CGPoint) -> Bool)?
    /// The drag ended: whether the page took the tab.
    @ObservationIgnored var finishPageDrop: ((Tab.ID) -> Bool)?
    /// A tab or favorite on its way to another place in the sidebar.
    @ObservationIgnored let sidebarDrag = SidebarDrag()
    /// Where the address pill is, for the permission popover to point at; nil without the full sidebar.
    @ObservationIgnored weak var addressAnchor: NSView?
    /// The address pill came or went: the window's layout points its popover again.
    @ObservationIgnored var addressAnchorMoved: (() -> Void)?

    /// The sidebar's top row: as tall as needed to center its buttons on the window buttons.
    var topRowHeight: CGFloat { isFullScreen ? 32 : max(28, buttonsMidY * 2) }
    /// Room the top row leaves on its left for the window buttons. None in full screen, where they're hidden.
    var topRowLeadingInset: CGFloat { isFullScreen ? 4 : buttonsTrailing + 4 }
}
