import BrowserCore
import SwiftUI

/// Dragging a folder's header onto another folder's: it goes inside it (`folders.moveToFolder`).
/// Tabs drag anywhere on their own (`SidebarDrag`). Headers report their frames in the sidebar's
/// space (`SidebarDrag.space`); the one under the pointer lights up.
@MainActor
@Observable
final class FolderDrop {
    /// The header under the pointer that takes the drop.
    private(set) var target: String?
    /// The folder whose header is being dragged, and how far.
    private(set) var dragging: String?
    private(set) var offset: CGSize = .zero

    @ObservationIgnored var frames: [String: CGRect] = [:]
    /// The tab list's visible part. Headers the list built but scrolled away sit outside it, maybe
    /// under the favorites, and take nothing.
    @ObservationIgnored var visible: CGRect = .null
    /// The same for the pinned tabs above the line.
    @ObservationIgnored var visiblePinned: CGRect = .null

    /// A shown header under `point` other than `excluding`.
    func header(at point: CGPoint, excluding: String? = nil) -> String? {
        guard visible.contains(point) || visiblePinned.contains(point) else { return nil }
        return frames.first { $0.key != excluding && $0.value.contains(point) }?.key
    }

    /// The header under `point` that `accepts` takes, now the drop target; nil clears it.
    @discardableResult
    func track(_ point: CGPoint, accepts: (String) -> Bool) -> String? {
        let hit = header(at: point).flatMap { accepts($0) ? $0 : nil }
        if hit != target {
            if hit != nil { Haptics.tap(target == nil ? .levelChange : .alignment) }
            target = hit
        }
        return hit
    }

    /// Ends a drop: the target it lands on, if any.
    func finish() -> String? {
        defer { target = nil }
        return target
    }

    func drag(_ name: String, by translation: CGSize) {
        if dragging != name {
            dragging = name
            Haptics.tap(.generic)
        }
        offset = translation
    }

    func endDrag() {
        Haptics.tap(.levelChange)
        withAnimation(Motion.resolved(Motion.standard)) {
            dragging = nil
            offset = .zero
        }
    }
}

extension View {
    /// A folder header that takes drops and can itself be dragged onto another folder's header.
    /// Released over no header, a nested folder goes back to the top level; over its own place,
    /// nothing changes.
    /// `isTabTarget`: a dragged tab would go in it.
    func folderDropTarget(_ name: String, drop: FolderDrop, isTabTarget: Bool, model: BrowserModel) -> some View {
        modifier(FolderDropTarget(name: name, drop: drop, isTabTarget: isTabTarget, model: model))
    }
}

private struct FolderDropTarget: ViewModifier {
    let name: String
    let drop: FolderDrop
    let isTabTarget: Bool
    let model: BrowserModel
    /// About a header's height: released closer to where it started, a folder stays put.
    private static let leaveDistance: CGFloat = 24

    func body(content: Content) -> some View {
        let lifted = drop.dragging == name
        let isTarget = isTabTarget || drop.target == name
        content
            .background(
                RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous)
                    .fill(Color.accentColor.opacity(isTarget ? 0.2 : 0))
            )
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SidebarDrag.space)) } action: { drop.frames[name] = $0 }
            .onDisappear { drop.frames[name] = nil }
            .scaleEffect(lifted ? 1.03 : 1)
            .shadow(color: .black.opacity(lifted ? 0.16 : 0), radius: lifted ? 6 : 0, y: lifted ? 2 : 0)
            .offset(lifted ? drop.offset : .zero)
            .zIndex(lifted ? 1 : 0)
            .transaction { if lifted { $0.animation = nil } }
            .motion(Motion.quick, value: isTarget)
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(SidebarDrag.space))
                    .onChanged { value in
                        drop.drag(name, by: value.translation)
                        drop.track(value.location) { model.tabs.canMoveFolder(name, into: $0) }
                    }
                    .onEnded { value in
                        let target = drop.finish()
                        drop.endDrag()
                        if let target {
                            run(target)
                        } else if abs(value.translation.height) > Self.leaveDistance,
                                  drop.header(at: value.location, excluding: name) == nil,
                                  model.tabs.canMoveFolder(name, into: nil) {
                            // Dragged off its place onto no folder at all: out to the top level.
                            run(nil)
                        }
                    }
            )
    }

    private func run(_ target: String?) {
        model.perform(CommandInvocation(.foldersMoveToFolder, ["name": .string(name), "folder": .string(target ?? "")]))
    }
}
