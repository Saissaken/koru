import AppKit
import BrowserCore
import SwiftUI
import WebEngine

/// Back or Forward. A click goes one page; pressing and holding, or a right-click, lists the
/// tab's earlier or later pages, nearest first, like Safari. Each runs `page.goToHistory`.
/// ⌘-click opens the page in a new tab instead, like Arc and Safari (`page.goToHistory` with `newTab`).
struct HistoryButton: View {
    let model: BrowserModel
    /// The window the button is in, whose own tab it goes back in (AR-08). Nil: the front window.
    let window: WindowState?
    let direction: Direction
    /// The selected page's state, so the list follows its navigation.
    let state: PageState?
    @State private var hovering = false

    enum Direction { case back, forward }

    private var enabled: Bool { direction == .back ? state?.canGoBack == true : state?.canGoForward == true }

    private var entries: [BackForwardItem] {
        let shown = model.content(of: window)
        guard enabled, let id = shown.tabs.selectedID, let page = shown.session.pages[id] else { return [] }
        let history = page.historyEntries
        return direction == .back ? history.back : history.forward
    }

    /// The tooltip, with the command's current keys, like ⌘[, so it follows a rebinding.
    private var helpText: Text {
        let keys = model.shortcutSymbols(for: direction == .back ? .pageBack : .pageForward)
        let base = direction == .back ? Text("Back. Hold for earlier pages, ⌘-click for a new tab.") : Text("Forward. Hold for later pages, ⌘-click for a new tab.")
        return keys.map { Text("\(base) (\($0))") } ?? base
    }

    var body: some View {
        Image(systemName: direction == .back ? "chevron.backward" : "chevron.forward")
            .font(.system(size: 13, weight: .medium))
            .frame(width: 26, height: 24)
            .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(.primary.opacity(hovering && enabled ? 0.08 : 0)))
            .contrastEdge(in: RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous), strength: hovering && enabled ? .hover : .off)
            .contentShape(Rectangle())
            .foregroundStyle(.secondary)
            .opacity(enabled ? 1 : 0.35)
            .onHover { hovering = $0 }
            .onTapGesture { if enabled { click() } }
            .onLongPressGesture(minimumDuration: 0.4) { if enabled { showMenu() } }
            // Full Keyboard Access: Return or Space goes one page; the list is in the context menu.
            .activatesFromKeyboard(activate: step)
            .contextMenu {
                ForEach(entries, id: \.offset) { entry in
                    Button(entry.title) { go(entry.offset) }
                }
            }
            .help(helpText)
            .accessibilityElement()
            .accessibilityLabel(direction == .back ? Text("Back") : Text("Forward"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { step() } }
            .accessibilityAction(named: Text("Show History")) { if enabled { showMenu() } }
            // Read as dimmed, and out of Tab's way, when there is no page to go to.
            .disabled(!enabled)
    }

    /// Commands act on the window in front: a button in a window behind brings its window there first.
    private func bringWindowForward() {
        if let window, !model.isFront(window) { model.focus(window) }
    }

    private func click() {
        bringWindowForward()
        if NSEvent.modifierFlags.contains(.command) {
            model.perform(CommandInvocation(.pageGoToHistory, ["offset": .integer(direction == .back ? -1 : 1), "newTab": .boolean(true)]))
        } else {
            step()
        }
    }

    private func step() {
        bringWindowForward()
        model.perform(CommandInvocation(direction == .back ? .pageBack : .pageForward))
    }

    private func go(_ offset: Int) {
        bringWindowForward()
        model.perform(CommandInvocation(.pageGoToHistory, ["offset": .integer(offset)]))
    }

    /// The same list as the right-click menu, under the pointer.
    private func showMenu() {
        guard let window = NSApp.keyWindow, let view = window.contentView, !entries.isEmpty else { return }
        let menu = NSMenu()
        for entry in entries {
            let offset = entry.offset
            menu.addItem(ActionMenuItem(title: entry.title) { go(offset) })
        }
        let point = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        menu.popUp(positioning: nil, at: point, in: view)
    }
}

/// A menu item that runs a closure. AppKit sends menu actions on the main thread.
final class ActionMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(ActionMenuItem.fire), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() {
        let handler = handler
        MainActor.assumeIsolated { handler() }
    }
}
