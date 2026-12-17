import SwiftUI

/// Pinning by dragging, as in Arc: a tab from the list dropped on the pinned tabs or the line under
/// them is pinned (`tabs.pin`); a pinned tab dragged below the line is unpinned (`tabs.unpin`).
/// The pinned section reports its frame in the sidebar's space (`FavoritesDrop.space`).
@MainActor
@Observable
final class PinDrop {
    /// A tab from the list is over the pinned tabs or the line: dropping pins it.
    private(set) var isTargeted = false
    /// A pinned tab is below the line: dropping unpins it.
    private(set) var isLeaving = false

    /// The pinned tabs and the line, in the sidebar's space.
    @ObservationIgnored var zone: CGRect = .null

    /// Whether `point` is over the pinned tabs or the line; updates the highlight.
    func track(_ point: CGPoint) -> Bool {
        let hit = !zone.isNull && point.y >= zone.minY && point.y <= zone.maxY
        if hit != isTargeted {
            if hit { Haptics.tap(.alignment) }
            isTargeted = hit
        }
        return hit
    }

    /// Whether a pinned tab at `point` is below the line.
    func trackLeaving(_ point: CGPoint) -> Bool {
        let out = !zone.isNull && point.y > zone.maxY
        if out != isLeaving {
            if out { Haptics.tap(.alignment) }
            isLeaving = out
        }
        return out
    }

    func clear() {
        if isTargeted { isTargeted = false }
        if isLeaving { isLeaving = false }
    }

    /// Ends a drag from the list: whether it pins the tab.
    func finish() -> Bool {
        defer { clear() }
        return isTargeted
    }

    /// Ends a drag of a pinned tab: whether it unpins it.
    func finishLeaving() -> Bool {
        defer { clear() }
        return isLeaving
    }
}

/// The line between the pinned tabs and the rest, like Arc's. While a tab is dragged over it, the
/// pinned tabs light up; with none pinned yet, a label says what dropping does. Clean Up at its end
/// closes every tab below it (`tabs.cleanUp`).
struct PinLine: View {
    let isTargeted: Bool
    let isEmpty: Bool
    /// Nil when there's nothing below the line to clean up.
    var cleanUp: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            line
            if let cleanUp, !isTargeted {
                Button(action: cleanUp) {
                    Label("Clean Up", systemImage: "arrow.down")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(hovering ? .secondary : .tertiary)
                }
                .buttonStyle(.plain)
                .help("Close every tab below the line. ⌘Z brings them back.")
                .onHover { hovering = $0 }
                .padding(.trailing, 8)
                .transition(.opacity)
            }
        }
        .motion(Motion.quick, value: cleanUp == nil)
    }

    private var line: some View {
        Capsule()
            .fill(isTargeted ? Color.accentColor : Color.primary.opacity(0.12))
            .frame(height: isTargeted ? 2 : 1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay {
                if isTargeted && isEmpty {
                    Label("Pin Tab", systemImage: "pin.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.regularMaterial, in: Capsule())
                        .transition(.opacity)
                }
            }
            .motion(Motion.quick, value: isTargeted)
            .accessibilityHidden(true)
    }
}
