import AppKit
import BrowserCore
import SwiftUI

/// Two fingers sideways on the sidebar move to the next or previous profile, like Arc's spaces.
///
/// The profile's favorites and tabs follow the fingers, and the neighbor slides in beside them, so
/// you see where you're going before you let go. Far enough or fast enough switches; less springs
/// back. The math is `SidebarSwipe` in BrowserCore; this turns trackpad events into it.
@MainActor
@Observable
final class ProfileSwipe {
    /// What a profile's sidebar shows, drawn beside the real one while it slides.
    struct Preview {
        /// Where it sits: 1 to the right of the live content, -1 to the left.
        let side: Int
        let favorites: [Favorite]
        let tabs: [Tab]
        let selectedTab: Tab.ID?
    }

    /// How far the live content is moved sideways.
    private(set) var offset: CGFloat = 0
    /// The other profile, beside the live content, while sliding.
    private(set) var preview: Preview?

    @ObservationIgnored private var swipe: SidebarSwipe?
    /// This gesture belongs to the swipe, momentum included, so nothing else scrolls with it.
    @ObservationIgnored private var owns = false
    @ObservationIgnored private var armed: Int?
    @ObservationIgnored private var samples: [(time: TimeInterval, dx: Double)] = []
    /// Bumped by each swipe, so a finishing animation never clears a newer one.
    @ObservationIgnored private var generation = 0

    /// The sidebar's width, which the layout keeps current: one profile is one width away.
    @ObservationIgnored var width = Double(BrowserLayoutView.defaultSidebarWidth)

    /// Feeds one scroll event that started over the sidebar. True: it's the swipe's; don't scroll.
    func handle(_ event: NSEvent, model: BrowserModel) -> Bool {
        // Momentum after the fingers lift follows the gesture it came from.
        if !event.momentumPhase.isEmpty { return owns }
        switch event.phase {
        case .began:
            begin(model)
            return false
        case .changed:
            return change(event, model: model)
        case .ended, .cancelled:
            let owned = owns
            end(model, cancelled: event.phase == .cancelled)
            return owned
        default:
            return owns
        }
    }

    private func begin(_ model: BrowserModel) {
        owns = false
        armed = nil
        samples = []
        // Mouse wheels have no phases and never get here; private windows don't switch.
        swipe = SidebarSwipe(
            width: width,
            hasPrevious: !model.isPrivate && model.profiles.neighbor(-1) != nil,
            hasNext: !model.isPrivate && model.profiles.neighbor(1) != nil
        )
    }

    private func change(_ event: NSEvent, model: BrowserModel) -> Bool {
        guard var swipe, event.hasPreciseScrollingDeltas else { return false }
        // With natural scrolling the deltas already follow the fingers; without it they're flipped.
        let follow = event.isDirectionInvertedFromDevice ? 1.0 : -1.0
        let dx = Double(event.scrollingDeltaX) * follow
        swipe.move(dx: dx, dy: Double(event.scrollingDeltaY) * follow)
        self.swipe = swipe
        guard swipe.axis == .horizontal else { return false }
        owns = true
        samples.append((event.timestamp, dx))
        samples.removeAll { event.timestamp - $0.time > 0.08 }
        if swipe.armedStep != armed {
            armed = swipe.armedStep
            // One light tap when letting go would switch, like a detent.
            if armed != nil { Haptics.tap(.alignment) }
        }
        guard !Self.reduceMotion else { return true }
        // Draw before deciding: the content moves on this very frame.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            offset = CGFloat(swipe.offset)
            let step = swipe.travel < 0 ? 1 : -1
            if model.profiles.neighbor(step) != nil, !model.isPrivate {
                if preview?.side != step { preview = Self.preview(of: model, step: step) }
            } else {
                preview = nil
            }
        }
        return true
    }

    private func end(_ model: BrowserModel, cancelled: Bool) {
        defer { swipe = nil }
        guard let swipe, owns else { return }
        let outcome: SidebarSwipe.Outcome = cancelled ? .cancel : swipe.end(velocity: velocity)
        generation += 1
        let current = generation
        guard case .switchProfile(let step) = outcome else {
            animate(.spring(duration: 0.32, bounce: 0.18), current) { self.offset = 0 }
            return
        }
        let leaving = Self.livePreview(of: model, side: -step)
        // Switch at once: the new profile is live the moment the fingers lift.
        model.switchProfile(step: step)
        guard !Self.reduceMotion else { return }
        // The new profile's real content takes the place its preview had, and the old one stays
        // beside it as the preview, so nothing jumps; then both glide the rest of the way.
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            offset += CGFloat(step * Int(width))
            preview = leaving
        }
        animate(.smooth(duration: 0.26), current) { self.offset = 0 }
    }

    /// Points a second, from the last few events; right is positive.
    private var velocity: Double {
        guard let first = samples.first, let last = samples.last, last.time > first.time else { return 0 }
        return samples.dropFirst().reduce(0) { $0 + $1.dx } / (last.time - first.time)
    }

    private func animate(_ animation: Animation, _ current: Int, _ change: @escaping () -> Void) {
        withAnimation(animation, change) { [weak self] in
            guard let self, generation == current else { return }
            preview = nil
        }
    }

    private static func preview(of model: BrowserModel, step: Int) -> Preview? {
        guard let profile = model.profiles.neighbor(step) else { return nil }
        let content = model.sidebarContent(of: profile.id)
        return Preview(side: step, favorites: content.favorites, tabs: content.tabs, selectedTab: content.selected)
    }

    private static func livePreview(of model: BrowserModel, side: Int) -> Preview {
        Preview(side: side, favorites: model.favorites, tabs: model.listedTabs, selectedTab: model.tabs.selectedID)
    }

    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// A still picture of a profile's favorites and tabs, laid out like the live sidebar, for the swipe.
struct SidebarPreview: View {
    let preview: ProfileSwipe.Preview
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !preview.favorites.isEmpty {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(preview.favorites) { favorite in
                        FaviconView(url: favorite.url, size: 20)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous).fill(.primary.opacity(0.06)))
                    }
                }
            }
            NewTabRow {}
            VStack(spacing: 2) {
                // Only what fits on screen; the rest appears when the profile is live.
                ForEach(preview.tabs.prefix(30)) { tab in
                    HStack(spacing: 8) {
                        FaviconView(url: tab.url, size: 16).frame(width: 16, height: 16)
                        Text(tab.displayTitle.isEmpty ? String(localized: "New Tab") : tab.displayTitle)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 8)
                    .frame(height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(tab.id == preview.selectedTab ? AnyShapeStyle(.background.opacity(0.85)) : AnyShapeStyle(.clear))
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
