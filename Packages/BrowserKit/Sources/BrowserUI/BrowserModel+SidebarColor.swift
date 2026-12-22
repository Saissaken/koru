import BrowserCore
import SwiftUI

/// The sidebar's tint: the profile's color, or, with Settings › Appearance › "Sidebar in the
/// page's color", the `theme-color` of the page in front.
extension BrowserModel {
    struct SidebarColor: Equatable {
        var color: Color?
        /// A page's color shows stronger than a profile's, so the sidebar reads as part of the page.
        var isPageColor = false
    }

    /// Reads the page's state only with the setting on, so that, off, page loads don't redraw the tint.
    func sidebarColor(isDark: Bool, in window: WindowState? = nil) -> SidebarColor {
        let shown = content(of: window)
        if shown.isPrivate { return SidebarColor(color: .indigo) }
        let page = settings.sidebarUsesPageColor ? shown.tabs.selected.flatMap { shown.state(of: $0.id)?.themeColor } : nil
        if let pageColor = PageColor.sidebar(page: page, enabled: settings.sidebarUsesPageColor, isPrivate: shown.isPrivate, isDark: isDark) {
            return SidebarColor(color: Color(.sRGB, red: pageColor.red, green: pageColor.green, blue: pageColor.blue), isPageColor: true)
        }
        return SidebarColor(color: (profiles.profile(shown.profileID) ?? activeProfile).color?.color)
    }
}
