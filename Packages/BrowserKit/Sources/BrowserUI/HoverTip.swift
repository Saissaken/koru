import SwiftUI

/// The label for the icon under the pointer, a favorite's or a profile's: its name, its keys, and
/// the middle of the icon's top edge in the sidebar.
struct HoverTip: Equatable, Sendable {
    let name: String
    let keys: String?
    let top: CGPoint

    /// The sidebar's content, which `top` is measured in.
    static let space = "hoverTip"
}

/// The hovered icon tells the sidebar its name through this.
struct HoverTipKey: PreferenceKey {
    static let defaultValue: HoverTip? = nil

    static func reduce(value: inout HoverTip?, nextValue: () -> HoverTip?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Shows the hovered icon's name on a small glass label above it. Goes around the whole sidebar,
    /// outside its glass containers: inside one, the tiles beside it draw over the label.
    func showsHoverTip() -> some View {
        overlayPreferenceValue(HoverTipKey.self, alignment: .bottomLeading) { HoverTipLabel(hovered: $0) }
            .coordinateSpace(.named(HoverTip.space))
    }
}

/// The label waits a moment before the first name, so passing over the icons shows nothing. From
/// one icon to the next it glides, and it never leaves the sidebar.
private struct HoverTipLabel: View {
    /// Between the icon and the label above it.
    private static let gap: CGFloat = 6

    let hovered: HoverTip?
    /// Stays while the label fades out, then goes.
    @State private var tip: HoverTip?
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

    private func label(_ tip: HoverTip) -> some View {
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
        .visualEffect { [top = tip.top, gap = Self.gap] content, proxy in
            let row = proxy.bounds(of: .named(HoverTip.space)) ?? .zero
            let left = min(max(row.minX + top.x - proxy.size.width / 2, row.minX), max(row.minX, row.maxX - proxy.size.width))
            return content.offset(x: left, y: row.minY + top.y - gap - proxy.size.height)
        }
    }

    private func follow(_ next: HoverTip?) async {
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
