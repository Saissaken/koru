import SwiftUI

extension View {
    /// Full Keyboard Access for a view that is a tap, not a Button (so a drag never clicks it):
    /// Tab reaches it, a ring in its shape shows where focus is, Return or Space runs `activate`,
    /// and Delete runs `delete` when there is one. Clicks never focus it, so mouse users see
    /// nothing new. While `keysEnabled` is false (a field inside is being edited) the keys pass on.
    func activatesFromKeyboard(
        radius: CGFloat = CornerRadius.row,
        keysEnabled: Bool = true,
        activate: @escaping () -> Void,
        delete: (() -> Void)? = nil
    ) -> some View {
        modifier(KeyboardActivation(radius: radius, keysEnabled: keysEnabled, activate: activate, delete: delete))
    }
}

private struct KeyboardActivation: ViewModifier {
    let radius: CGFloat
    let keysEnabled: Bool
    let activate: () -> Void
    let delete: (() -> Void)?
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable(interactions: .activate)
            .focused($focused)
            .focusEffectDisabled()
            .overlay { if focused { RowFocusRing(radius: radius) } }
            .onKeyPress(.return) { run(activate) }
            .onKeyPress(.space) { run(activate) }
            .onKeyPress(.delete) { delete.map { run($0) } ?? .ignored }
    }

    private func run(_ action: () -> Void) -> KeyPress.Result {
        guard keysEnabled else { return .ignored }
        action()
        return .handled
    }
}
