import SwiftUI

/// What the pointer is over in the profile switcher: the profile's name, its keys, and where its
/// icon's middle is across the bottom of the sidebar.
struct ProfileNameTip: Equatable, Sendable {
    let name: String
    let keys: String?
    let middle: CGFloat

    /// The bottom of the sidebar, which `middle` is measured in.
    static let space = "profileNameTip"
}

/// The hovered icon tells the bottom of the sidebar its name through this.
struct ProfileNameTipKey: PreferenceKey {
    static let defaultValue: ProfileNameTip? = nil

    static func reduce(value: inout ProfileNameTip?, nextValue: () -> ProfileNameTip?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Shows the hovered profile's name on a small glass label above its icon. Goes outside the
    /// glass container, so the label doesn't melt into the active icon's glass.
    func showsProfileNameTip() -> some View {
        overlayPreferenceValue(ProfileNameTipKey.self, alignment: .bottomLeading) { ProfileNameTipLabel(hovered: $0) }
            .coordinateSpace(.named(ProfileNameTip.space))
    }
}

/// The label waits a moment before the first name, so passing over the icons shows nothing. From
/// one icon to the next it glides, and it never leaves the sidebar.
private struct ProfileNameTipLabel: View {
    /// The switcher's height plus a gap: the label sits just above the icons.
    private static let lift: CGFloat = 35

    let hovered: ProfileNameTip?
    /// Stays while the label fades out, then goes.
    @State private var tip: ProfileNameTip?
    @State private var isShown = false

    var body: some View {
        ZStack {
            if let tip { label(tip) }
        }
        .allowsHitTesting(false)
        // The icon already says its name to VoiceOver.
        .accessibilityHidden(true)
        .task(id: hovered) { await follow(hovered) }
    }

    private func label(_ tip: ProfileNameTip) -> some View {
        HStack(spacing: 6) {
            Text(tip.name)
                .fontWeight(.semibold)
                .truncationMode(.tail)
            if let keys = tip.keys {
                Text(keys).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .floatingGlass(in: Capsule())
        .scaleEffect(isShown || Motion.reducesMotion ? 1 : 0.9, anchor: .bottom)
        .opacity(isShown ? 1 : 0)
        .visualEffect { [middle = tip.middle, lift = Self.lift] content, proxy in
            let row = proxy.bounds(of: .named(ProfileNameTip.space)) ?? .zero
            let left = min(max(row.minX + middle - proxy.size.width / 2, row.minX), max(row.minX, row.maxX - proxy.size.width))
            return content.offset(x: left, y: -lift)
        }
    }

    private func follow(_ next: ProfileNameTip?) async {
        do {
            if let next {
                if isShown {
                    withAnimation(Motion.resolved(Motion.quick)) { tip = next }
                } else {
                    tip = next
                    try await Task.sleep(for: .milliseconds(300))
                    withAnimation(Motion.resolved(Motion.quick)) { isShown = true }
                }
            } else if tip != nil {
                // Long enough to cross the gap between two icons.
                try await Task.sleep(for: .milliseconds(80))
                withAnimation(Motion.resolved(Motion.quick)) { isShown = false }
                try await Task.sleep(for: .milliseconds(300))
                tip = nil
            }
        } catch {
            // The pointer moved on: the next call takes it from here.
        }
    }
}
