import BrowserCore
import Foundation
import WebEngine

/// Muted tabs, and the zoom each site of the profile shows at.
extension ProfileSession {
    func isMuted(_ id: Tab.ID) -> Bool { mutedTabs.contains(id) }

    /// Mutes or unmutes a tab, awake or asleep. False when this Mac's WebKit can't.
    func setMuted(_ muted: Bool, tab id: Tab.ID) -> Bool {
        guard PageController.canMute else { return false }
        if muted { mutedTabs.insert(id) } else { mutedTabs.remove(id) }
        pages[id]?.setMuted(muted)
        return true
    }

    /// Sets a tab's zoom and remembers it for its site, so every tab of the site follows.
    /// A page without a site, like a file, changes alone.
    func setZoom(_ zoom: Double, in id: Tab.ID) {
        let page = page(for: id)
        guard let site = SitePermissionStore.site(of: page.state.url) else {
            page.zoom = zoom
            return
        }
        zooms.set(zoom, for: site)
        let level = zooms.zoom(for: site)
        for open in pages.values where SitePermissionStore.site(of: open.state.url) == site { open.zoom = level }
    }
}
