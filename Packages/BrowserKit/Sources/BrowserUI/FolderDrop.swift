import BrowserCore
import SwiftUI

/// Dropping on a folder's header in the sidebar: a dragged tab goes in that folder
/// (`tabs.moveToFolder`), a dragged folder goes inside it (`folders.moveToFolder`). Headers report
/// their frames in the sidebar's space (`FavoritesDrop.space`); the one under the pointer lights up.
@MainActor
@Observable
final class FolderDrop {
    /// The header under the pointer that takes the drop.
    private(set) var target: String?
    /// The folder whose header is being dragged, and how far.
    private(set) var dragging: String?
    private(set) var offset: CGSize = .zero

    @ObservationIgnored var frames: [String: CGRect] = [:]

    /// The header under `point` that `accepts` takes, now the drop target; nil clears it.
    @discardableResult
    func track(_ point: CGPoint, accepts: (String) -> Bool) -> String? {
        let hit = frames.first { $0.value.contains(point) && accepts($0.key) }?.key
        if hit != target {
            if hit != nil { Haptics.tap(.alignment) }
            target = hit
        }
        return hit
    }

    func clear() { target = nil }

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
    func folderDropTarget(_ name: String, drop: FolderDrop, model: BrowserModel) -> some View {
        modifier(FolderDropTarget(name: name, drop: drop, model: model))
    }
}

private struct FolderDropTarget: ViewModifier {
    let name: String
    let drop: FolderDrop
    let model: BrowserModel
    /// About a header's height: released closer to where it started, a folder stays put.
    private static let leaveDistance: CGFloat = 24

    func body(content: Content) -> some View {
        let lifted = drop.dragging == name
        content
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(drop.target == name ? 0.2 : 0))
            )
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(FavoritesDrop.space)) } action: { drop.frames[name] = $0 }
            .onDisappear { drop.frames[name] = nil }
            .scaleEffect(lifted ? 1.03 : 1)
            .shadow(color: .black.opacity(lifted ? 0.16 : 0), radius: lifted ? 6 : 0, y: lifted ? 2 : 0)
            .offset(lifted ? drop.offset : .zero)
            .zIndex(lifted ? 1 : 0)
            .transaction { if lifted { $0.animation = nil } }
            .motion(Motion.quick, value: drop.target == name)
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(FavoritesDrop.space))
                    .onChanged { value in
                        drop.drag(name, by: value.translation)
                        drop.track(value.location) { model.tabs.canMoveFolder(name, into: $0) }
                    }
                    .onEnded { value in
                        let target = drop.finish()
                        drop.endDrag()
                        if let target {
                            run(target)
                        } else if TabFolder.parent(of: name) != nil, abs(value.translation.height) > Self.leaveDistance {
                            // Dragged off its place onto no folder: out to the top level.
                            run(nil)
                        }
                    }
            )
    }

    private func run(_ target: String?) {
        model.perform(CommandInvocation(.foldersMoveToFolder, ["name": .string(name), "folder": .string(target ?? "")]))
    }
}
