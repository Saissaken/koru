import BrowserCore
import SwiftUI
import WebEngine

/// A thin accent line along the top of the page while it loads, like Safari's.
/// It eases forward with the page's progress; when the page is done it runs to the end, then
/// fades. Nothing draws while idle.
struct LoadingBar: View {
    static let height: CGFloat = 2
    let model: BrowserModel
    /// The width on screen, from 0 to 1.
    @State private var shown: Double = 0
    @State private var visible = false
    /// Bumped by each new load, so the end of an old one never hides it.
    @State private var generation = 0

    var body: some View {
        let state = model.tabs.selectedID.flatMap(model.state(of:))
        let loading = state?.isLoading == true
        // Never at 0: a sliver shows at once, so a click always looks answered.
        let progress = max(0.08, state?.progress ?? 0)
        // The card's corners are round with the sidebar or a split: keep the line inside them.
        let rounded = model.settings.isSidebarVisible || model.tabs.visibleSplit != nil
        // Grows by scaling, not by resizing: a new width each animation frame would lay out and
        // redraw the line every frame, and the window waits for each redraw while a page loads.
        Capsule()
            .fill(Color.accentColor)
            .scaleEffect(x: shown, y: 1, anchor: .leading)
            .opacity(visible ? 1 : 0)
            .frame(height: Self.height)
        .padding(.horizontal, rounded ? PageArea.cornerRadius : 0)
        .onAppear { if loading { start(at: progress) } }
        .onChange(of: loading) { _, now in
            if now { start(at: progress) } else { finish() }
        }
        .onChange(of: progress) { _, value in
            guard loading, visible else { return }
            withAnimation(Motion.resolved(Motion.standard)) { shown = value }
        }
        // Another tab is another page: its own line, or none, at once.
        .onChange(of: model.tabs.selectedID) {
            if loading { start(at: progress) } else { hide() }
        }
        .accessibilityHidden(true)
    }

    /// A new load starts a new line, so it never shrinks back from the last one.
    private func start(at progress: Double) {
        generation += 1
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            shown = progress
            visible = true
        }
    }

    private func finish() {
        guard visible else { return }
        let current = generation
        withAnimation(Motion.resolved(Motion.quick)) { shown = 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard generation == current else { return }
            withAnimation(Motion.resolved(Motion.quick)) { visible = false }
            try? await Task.sleep(for: .milliseconds(250))
            if generation == current { shown = 0 }
        }
    }

    private func hide() {
        generation += 1
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            visible = false
            shown = 0
        }
    }
}
