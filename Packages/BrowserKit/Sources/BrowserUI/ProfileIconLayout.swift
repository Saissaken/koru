import BrowserCore
import SwiftUI

/// What a view in the profile switcher is, so `ProfileIconLayout` knows its place.
enum ProfileIconRole: LayoutValueKey, Sendable {
    case profile, privateBrowsing, newProfile

    static let defaultValue = ProfileIconRole.profile
}

/// Lays out the profile switcher's icons in as many rows as the sidebar's width needs
/// (`ProfileIconRows`), always as wide as the sidebar gives it.
struct ProfileIconLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? CGFloat(ProfileIconRows.iconWidth)
        return CGSize(width: width, height: CGFloat(rows(subviews, width: width).height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = rows(subviews, width: bounds.width)
        let icon = ProposedViewSize(width: ProfileIconRows.iconWidth, height: ProfileIconRows.iconHeight)
        var index = 0
        for subview in subviews {
            let origin: (x: Double, y: Double)
            switch subview[ProfileIconRole.self] {
            case .profile:
                origin = rows.origin(of: index)
                index += 1
            case .privateBrowsing: origin = rows.privateOrigin(width: bounds.width)
            case .newProfile: origin = rows.newProfileOrigin(width: bounds.width)
            }
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(origin.x), y: bounds.minY + CGFloat(origin.y)), proposal: icon)
        }
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> ProfileIconRows {
        ProfileIconRows(count: subviews.count(where: { $0[ProfileIconRole.self] == .profile }), width: width)
    }
}
