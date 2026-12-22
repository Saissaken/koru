import BrowserCore
import SwiftUI

/// Dragging a tab onto another profile's icon at the foot of the sidebar moves it there, like Arc
/// (`tabs.moveToProfile`). The icons report their frames in the sidebar's space (`FavoritesDrop.space`);
/// the one under the pointer lights up.
@MainActor
@Observable
final class ProfileDrop {
    /// The profile whose icon the tab is over: dropping moves the tab there.
    private(set) var target: Profile.ID?

    /// Each profile's icon, in the sidebar's space.
    @ObservationIgnored var icons: [Profile.ID: CGRect] = [:]

    /// Whether `point` is over the icon of one of `profiles` (the ones a tab can move to); updates
    /// the highlight.
    func track(_ point: CGPoint, among profiles: [Profile.ID]) -> Bool {
        let hit = profiles.first { icons[$0]?.insetBy(dx: -2, dy: -4).contains(point) == true }
        if hit != target {
            if hit != nil { Haptics.tap(target == nil ? .levelChange : .alignment) }
            target = hit
        }
        return hit != nil
    }

    func clear() {
        if target != nil { target = nil }
    }

    /// Ends the drag: the profile to move the tab to, when it was let go over one.
    func finish() -> Profile.ID? {
        defer { clear() }
        return target
    }
}
