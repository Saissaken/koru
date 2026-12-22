import BrowserCore
import Observation
import SwiftUI
import WebEngine

/// One browser window's own state (AR-08). The model keeps what windows share: profiles, their
/// tabs, settings, downloads. A window keeps which profile it shows. The window in front shows the
/// active profile, and commands act on it; a window behind keeps showing the profile it had when
/// another window came in front. See docs/features/windows.md.
@MainActor
@Observable
public final class WindowState {
    /// The profile this window shows while it is behind another. Set when it leaves the front.
    public internal(set) var profileID: Profile.ID
    /// This window shows the private session instead of a profile.
    public internal(set) var isPrivate = false

    init(profileID: Profile.ID) {
        self.profileID = profileID
    }
}

/// What one window shows, for its views: the session on screen in it, read the way the model
/// reads the front window's. Changes still go through commands, which act on the front window;
/// a click in a window brings it to the front first.
@MainActor
struct WindowContent {
    let session: ProfileSession
    /// The profile shown, or the private session's own id.
    var profileID: Profile.ID { session.profileID }
    var isPrivate: Bool { session.isEphemeral }
    var tabs: TabList { session.tabs }
    var favorites: [Favorite] { session.library.favorites }
    /// For many tabs at once, like the sidebar's rows.
    var favoriteSites: FavoriteSites { session.library.favoriteSites }
    /// Whether the tile shows as the page on screen.
    func isShowing(_ favorite: Favorite) -> Bool { session.library.isShowing(favorite, selected: tabs.selected) }
    func state(of id: Tab.ID) -> PageState? { session.pageModels[id]?.state }
    func progress(of id: Tab.ID) -> Double? { session.pageModels[id]?.progress }
    func pageModel(of id: Tab.ID) -> PageModel? { session.pageModels[id] }
    func page(for id: Tab.ID) -> PageController { session.page(for: id) }
    /// The tabs in the sidebar's list: every tab except those a favorite holds.
    var listedTabs: [Tab] { session.listedTabs }
    var pinnedTabs: [Tab] { listedTabs.filter(\.isPinned) }
    var unpinnedTabs: [Tab] { listedTabs.filter { !$0.isPinned } }
    var archivedTabs: [Tab] { session.archivedTabs }
    var canReopenClosedTab: Bool { session.canReopenClosedTab }
}

/// The window a view is in. Nil outside a browser window, where views show the front window.
private struct BrowserWindowKey: EnvironmentKey {
    static var defaultValue: WindowState? { nil }
}

extension EnvironmentValues {
    var browserWindow: WindowState? {
        get { self[BrowserWindowKey.self] }
        set { self[BrowserWindowKey.self] = newValue }
    }
}
