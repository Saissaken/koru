import AppKit
import SwiftUI

/// Drag to reorder, for the sidebar's tabs, favorites and profiles.
///
/// The item follows the pointer, the others slide out of its way as it passes them, and the
/// trackpad taps once at each new place and again on drop. Items in one group are the same size,
/// so their places ("slots") are measured once when the drag starts.
@MainActor
@Observable
final class ReorderState<ID: Hashable> {
    private(set) var dragging: ID?
    private(set) var offset: CGSize = .zero

    @ObservationIgnored var frames: [ID: CGRect] = [:]
    @ObservationIgnored private var slots: [CGRect] = []
    @ObservationIgnored private var start = 0
    @ObservationIgnored private var current = 0

    func changed(_ id: ID, translation: CGSize, order: [ID], move: (ID, Int) -> Void) {
        if dragging != id {
            let measured = order.compactMap { frames[$0] }
            guard measured.count == order.count, let index = order.firstIndex(of: id) else { return }
            slots = measured
            start = index
            current = index
            dragging = id
            Haptics.tap(.generic)
        }
        guard slots.indices.contains(start) else { return }
        let origin = slots[start]
        let pointer = CGPoint(x: origin.midX + translation.width, y: origin.midY + translation.height)
        let target = slots.indices.min { distance(slots[$0], pointer) < distance(slots[$1], pointer) } ?? current
        if target != current {
            current = target
            Haptics.tap(.alignment)
            withAnimation(Self.motion(.snappy(duration: 0.22))) { move(id, target) }
        }
        let place = slots[current]
        offset = CGSize(width: pointer.x - place.midX, height: pointer.y - place.midY)
    }

    func ended() {
        guard dragging != nil else { return }
        Haptics.tap(.levelChange)
        withAnimation(Self.motion(.spring(duration: 0.25, bounce: 0.2))) {
            dragging = nil
            offset = .zero
        }
    }

    /// No sliding with Reduce Motion on: items jump to their places.
    private static func motion(_ animation: Animation) -> Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : animation
    }

    private func distance(_ slot: CGRect, _ point: CGPoint) -> CGFloat {
        hypot(slot.midX - point.x, slot.midY - point.y)
    }
}

enum Haptics {
    /// A light tap on Force Touch trackpads; does nothing elsewhere or when turned off in System Settings.
    @MainActor static func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

extension View {
    /// Lets this item be dragged to a new place among `order`. `move` puts it at an index of `order`.
    /// Put the group in `.coordinateSpace(.named(space))`.
    func reorderable<ID: Hashable>(
        _ id: ID, in order: [ID], state: ReorderState<ID>, space: String, move: @escaping (ID, Int) -> Void
    ) -> some View {
        modifier(Reorderable(id: id, order: order, state: state, space: space, move: move))
    }
}

private struct Reorderable<ID: Hashable>: ViewModifier {
    let id: ID
    let order: [ID]
    let state: ReorderState<ID>
    let space: String
    let move: (ID, Int) -> Void

    func body(content: Content) -> some View {
        let lifted = state.dragging == id
        let index = order.firstIndex(of: id) ?? 0
        content
            .scaleEffect(lifted ? 1.03 : 1)
            .shadow(color: .black.opacity(lifted ? 0.16 : 0), radius: lifted ? 6 : 0, y: lifted ? 2 : 0)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: lifted)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { state.frames[id] = $0 }
            .offset(lifted ? state.offset : .zero)
            .zIndex(lifted ? 1 : 0)
            // The lifted item follows the pointer exactly; only the others slide.
            .transaction { if lifted { $0.animation = nil } }
            .highPriorityGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(space))
                    .onChanged { value in state.changed(id, translation: value.translation, order: order, move: move) }
                    .onEnded { _ in state.ended() }
            )
            .accessibilityAction(named: Text("Move Up")) { if index > 0 { move(id, index - 1) } }
            .accessibilityAction(named: Text("Move Down")) { if index < order.count - 1 { move(id, index + 1) } }
    }
}
