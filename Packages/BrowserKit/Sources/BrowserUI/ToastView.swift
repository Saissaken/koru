import AppKit
import BrowserCore
import SwiftUI

/// A short confirmation at the top of the page, like "Link Copied". It fades by itself.
/// After clearing or closing something it carries an Undo button for a few seconds.
struct ToastView: View {
    let model: BrowserModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let toast = model.toast {
                HStack(spacing: 12) {
                    Label(toast.text, systemImage: toast.symbol)
                    if let action = toast.actionTitle {
                        Button(action) { try? model.undoFromToast() }
                            .buttonStyle(.plain)
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                            .help(String(localized: "Undo (⌘Z)"))
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .floatingGlass(in: Capsule(), interactive: toast.actionTitle != nil)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
                .id(toast.id)
            }
        }
        .padding(4)
        // The same spring as the rest of Koru's cards; a plain fade with Reduce Motion on.
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(duration: 0.3, bounce: 0.16), value: model.toast)
    }
}

/// A hosting view that clicks go through, for overlays that only show something.
final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The toast's host: clicks go through to the page unless the toast has a button.
final class ToastHostingView: NSHostingView<ToastView> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        rootView.model.toast?.actionTitle == nil ? nil : super.hitTest(point)
    }
}

/// An undo that runs at most once, from the toast's button, ⌘Z or the `toast.undo` command.
@MainActor
final class UndoOnce {
    private var action: (@MainActor () -> Void)?
    weak var undoManager: UndoManager?

    init(_ action: @escaping @MainActor () -> Void) { self.action = action }

    var isDone: Bool { action == nil }

    func run() {
        guard let action else { return }
        self.action = nil
        // Undone from the toast: ⌘Z shouldn't offer it again.
        undoManager?.removeAllActions(withTarget: self)
        action()
    }
}

extension BrowserModel {
    /// How long a toast with Undo stays: long enough to notice and reach for it.
    static let undoToastSeconds = 5.0

    /// Shows a short confirmation over the page for a moment.
    public func showToast(_ text: String, symbol: String = "checkmark.circle.fill") {
        present(Toast(text: text, symbol: symbol), for: 1.6, announcing: text)
    }

    /// Says what just happened, with an Undo button for 5 seconds. ⌘Z (Edit › Undo `actionName`) undoes it too.
    /// For things that used to ask "Are you sure?": they happen at once and can be taken back.
    func showUndoToast(_ text: String, symbol: String, actionName: String, undo: @escaping @MainActor () -> Void) {
        let once = UndoOnce(undo)
        if let undoManager = NSApp.keyWindow?.undoManager ?? NSApp.mainWindow?.undoManager {
            undoManager.registerUndo(withTarget: once) { target in
                MainActor.assumeIsolated { target.run() }
            }
            undoManager.setActionName(actionName)
            once.undoManager = undoManager
        }
        present(Toast(text: text, symbol: symbol, actionTitle: String(localized: "Undo")), for: Self.undoToastSeconds,
                announcing: String(localized: "\(text). Press Command-Z to undo."))
        toastUndo = once
    }

    /// Runs the toast's Undo, for its button and the `toast.undo` command.
    func undoFromToast() throws {
        guard let undo = toastUndo, !undo.isDone else { throw CommandError.unavailable("There's nothing to undo.") }
        toastUndo = nil
        toast = nil
        toastTask?.cancel()
        undo.run()
    }

    private func present(_ newToast: Toast, for seconds: Double, announcing text: String) {
        toast = newToast
        toastUndo = nil
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.toast = nil
            self?.toastUndo = nil
        }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
