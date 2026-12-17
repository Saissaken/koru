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
    func sidebarColor(isDark: Bool) -> SidebarColor {
        if isPrivate { return SidebarColor(color: .indigo) }
        let page = settings.sidebarUsesPageColor ? tabs.selected.flatMap { state(of: $0.id)?.themeColor } : nil
        if let pageColor = PageColor.sidebar(page: page, enabled: settings.sidebarUsesPageColor, isPrivate: isPrivate, isDark: isDark) {
            return SidebarColor(color: Color(.sRGB, red: pageColor.red, green: pageColor.green, blue: pageColor.blue), isPageColor: true)
        }
        return SidebarColor(color: activeProfile.color?.color)
    }
}
