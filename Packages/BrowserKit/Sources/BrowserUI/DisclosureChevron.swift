import SwiftUI

/// The arrow of a section that opens and closes, like a sidebar folder or the Archive. Closed, it
/// points in the reading direction (right, or left in Arabic and Hebrew); open, it points down.
struct DisclosureChevron: View {
    let isOpen: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        // `chevron.forward` is mirrored right to left, so it turns the other way to point down.
        Image(systemName: "chevron.forward")
            .font(.system(size: 10, weight: .semibold))
            .rotationEffect(.degrees(isOpen ? (layoutDirection == .rightToLeft ? -90 : 90) : 0))
    }
}
