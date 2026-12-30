import AppKit
import BrowserCore
import SwiftUI
import WebEngine

struct TabRow: View {
    let tab: Tab
    /// The tab's live page, nil while it sleeps. Read here, not by the sidebar, so a page's change
    /// redraws only its own row (AR-05).
    let page: PageModel?
    let isSelected: Bool
    let isFavorite: Bool
    var isAgentTab = false
    /// Shared by the rows so the selection slides from the old tab to the new one.
    var selection: Namespace.ID?
    var isPrivate = false
    /// ⌘W, or the person's own keys, for the close button's tooltip.
    var closeKeys: String?
    let select: () -> Void
    let close: () -> Void
    let toggleFavorite: () -> Void
    /// Runs a command on this row's tab, for the context menu.
    let command: (CommandID) -> Void
    var hasOtherTabs = true
    var hasTabsBelow = true
    /// Rename Tab is editing this row's name.
    var isRenaming = false
    /// Keeps the typed name; nil leaves the name as it was (Escape).
    var rename: (String?) -> Void = { _ in }
    /// The sidebar's folders, for Move to Folder.
    var folders: [String] = []
    /// Files the tab in a folder; nil takes it out. A new name makes the folder.
    var moveToFolder: (String?) -> Void = { _ in }
    /// Picked with ⌘-click or ⇧-click, with the other picked tabs.
    var picked = PickedTabs()
    /// The container whose sign-ins the tab uses; nil for the profile's own.
    var container: TabContainer?
    /// A live folder's item that came in since you last looked: it gets a dot.
    var isNewLiveItem = false
    @State private var hovering = false

    private var state: PageState? { page?.state }
    private var showsClose: Bool { (hovering || isSelected) && tab.offersClose(isOpen: page != nil || isSelected) }

    var body: some View {
        HStack(spacing: 8) {
            icon.frame(width: 16, height: 16).motion(Motion.quick, value: state?.isLoading == true)
            if isRenaming {
                TabNameField(name: tab.customTitle ?? tab.displayTitle(live: state?.title), rename: rename)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    // The tab's note (`tabs.setNote`), on one line; the whole note shows on hover.
                    if let note = tab.note {
                        Text(TabNote.oneLine(note))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                // Sleeping tabs (no live page) are a little quieter.
                .opacity(state == nil && !isSelected ? 0.65 : 1)
                .help(tab.note ?? "")
            }
            Spacer(minLength: 0)
            if state?.hasWaitingDialog == true && !hovering { WaitingDialogDot() }
            if isNewLiveItem && !hovering {
                // A live folder's new item; the dot goes when you open the tab.
                Circle().fill(Color.accentColor).frame(width: 7, height: 7).help("New since you last looked").accessibilityHidden(true)
            }
            if let container { ContainerDot(container: container) }
            if isMuted || state?.isPlayingSound == true { speaker }
            if isAgentTab && !hovering {
                Image(systemName: "sparkles")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .help("Opened by an agent")
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            if showsClose {
                CloseTabButton(keys: closeKeys, action: close)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background { highlight }
        .contentShape(Rectangle())
        .onTapGesture {
            // ⌥-click shows this tab beside the current one, like Arc, or adds it to the split on screen.
            // ⌘-click and ⇧-click pick several tabs, as in Finder.
            let flags = NSEvent.modifierFlags
            if flags.contains(.shift) {
                picked.pick(.range)
            } else if flags.contains(.command) {
                picked.pick(.add)
            } else if flags.contains(.option), !isSelected {
                command(.splitAdd)
            } else {
                select()
            }
        }
        // A middle click closes the tab, as in Safari.
        .background { MiddleClickMonitor(action: close) }
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
        // Closing a pinned tab from its row takes the ✕ away while the pointer is still there.
        .motion(Motion.quick, value: showsClose)
        // Full Keyboard Access: Tab reaches the row, Return or Space picks it, Delete closes it.
        // While the name is edited, these keys belong to the field.
        .activatesFromKeyboard(keysEnabled: !isRenaming, activate: select, delete: close)
        .contextMenu {
            // A picked row's menu acts on every picked tab.
            if picked.isPicked, picked.count > 1 { PickedTabsMenu(picked: picked, folders: folders) } else { menu }
        }
        // While renaming, VoiceOver reaches the name field inside the row.
        .accessibilityElement(children: isRenaming ? .contain : .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityState)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, select)
        .accessibilityAction(named: Text("Close Tab"), close)
        .accessibilityAction(named: Text("Rename Tab")) { command(.tabsRename) }
        .accessibilityAction(named: picked.isPicked ? Text("Remove from Selection") : Text("Add to Selection")) { picked.pick(.add) }
        .accessibilityAction(named: isMuted ? Text("Unmute Tab") : Text("Mute Tab")) { command(.tabsMute) }
        // The same items the context menu offers, and only when it offers them.
        .accessibilityActions { conditionalActions }
    }

    @ViewBuilder private var conditionalActions: some View {
        if tab.url != nil {
            Button("Copy Link") { command(.tabsCopyLink) }
            Button("Duplicate Tab") { command(.tabsDuplicate) }
            if !isPrivate {
                Button(isFavorite ? LocalizedStringKey("Remove from Favorites") : LocalizedStringKey("Add to Favorites"), action: toggleFavorite)
            }
        }
        // Split view shows the current tab beside this one.
        if !isSelected { Button("Open in Split View") { command(.splitOpen) } }
        if tab.isPinned {
            Button("Unpin Tab") { command(.tabsUnpin) }
        } else {
            if tab.url != nil { Button("Pin Tab") { command(.tabsPin) } }
        }
        Button("New Folder with Tab") { command(.foldersCreate) }
        if tab.folder != nil { Button("Remove from Folder") { moveToFolder(nil) } }
    }

    private var isMuted: Bool { state?.isMuted == true }

    /// Shows the tab plays sound, or was muted; a click mutes or unmutes it.
    private var speaker: some View {
        Button { command(.tabsMute) } label: {
            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 11))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(isMuted ? "Unmute Tab" : "Mute Tab")
        .accessibilityLabel(isMuted ? "Unmute Tab" : "Mute Tab")
        .transition(.opacity)
    }

    /// Like Safari and Arc: every item runs a command on this tab.
    @ViewBuilder private var menu: some View {
        Button("Copy Link") { command(.tabsCopyLink) }
            .disabled(tab.url == nil)
        Button("Duplicate Tab") { command(.tabsDuplicate) }
            .disabled(tab.url == nil)
        Button("Rename Tab…") { command(.tabsRename) }
        Button(tab.note == nil ? LocalizedStringKey("Add Note…") : LocalizedStringKey("Edit Note…")) { command(.tabsSetNote) }
        if tab.isPinned {
            Button("Unpin Tab") { command(.tabsUnpin) }
        } else {
            Button("Pin Tab") { command(.tabsPin) }
                .disabled(tab.url == nil)
        }
        folderMenu
        Divider()
        // Split view shows the current tab beside this one.
        Button("Open in Split View") { command(.splitOpen) }
            .disabled(isSelected)
        if !isPrivate {
            Button(isFavorite ? LocalizedStringKey("Remove from Favorites") : LocalizedStringKey("Add to Favorites"), action: toggleFavorite)
                .disabled(tab.url == nil)
        }
        Button(isMuted ? LocalizedStringKey("Unmute Tab") : LocalizedStringKey("Mute Tab")) { command(.tabsMute) }
        Button("Sleep Tab") { command(.tabsSleep) }
            .disabled(state == nil)
        Button("Sleep Other Tabs") { command(.tabsSleepOthers) }
            .disabled(!hasOtherTabs)
        Divider()
        Button("Close Tab", action: close)
        Button("Close Other Tabs") { command(.tabsCloseOthers) }
            .disabled(!hasOtherTabs)
        Button("Close Tabs Below") { command(.tabsCloseBelow) }
            .disabled(!hasTabsBelow)
    }

    /// New Folder with Tab, and Move to Folder with every other folder.
    @ViewBuilder private var folderMenu: some View {
        Button("New Folder with Tab") { command(.foldersCreate) }
        let others = folders.filter { $0 != tab.folder }
        if !others.isEmpty || tab.folder != nil {
            Menu("Move to Folder") {
                ForEach(others, id: \.self) { name in
                    Button(name) { moveToFolder(name) }
                }
                if tab.folder != nil {
                    if !others.isEmpty { Divider() }
                    Button("Remove from Folder") { moveToFolder(nil) }
                }
            }
        }
    }

    /// The page's live title when awake: a title change redraws only this row (AR-05).
    private var title: String {
        let shown = tab.displayTitle(live: state?.title)
        return shown.isEmpty ? String(localized: "New Tab") : shown
    }

    /// The selected tab's fill moves between rows instead of jumping, like a segmented control.
    @ViewBuilder private var highlight: some View {
        ZStack {
            if isSelected, let selection {
                RowHighlight(isSelected: true).matchedGeometryEffect(id: "selectedTab", in: selection)
            } else {
                RowHighlight(isSelected: isSelected, hovering: hovering)
            }
            if picked.isPicked {
                RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous)
                    .fill(Color.accentColor.opacity(0.22))
                    .transition(.opacity)
            }
        }
    }

    /// What the eye sees but VoiceOver wouldn't: loading, asleep, opened by an agent.
    private var accessibilityState: String {
        var parts: [String] = []
        if state?.isLoading == true { parts.append(String(localized: "Loading")) }
        if state == nil { parts.append(String(localized: "Asleep")) }
        if isAgentTab { parts.append(String(localized: "Opened by an agent")) }
        if isNewLiveItem { parts.append(String(localized: "New")) }
        if let container { parts.append(String(localized: "In container \(container.name)")) }
        if picked.isPicked { parts.append(String(localized: "In the selection")) }
        if let note = tab.note { parts.append(String(localized: "Note: \(note)")) }
        if isMuted {
            parts.append(String(localized: "Muted"))
        } else if state?.isPlayingSound == true {
            parts.append(String(localized: "Playing sound"))
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private var icon: some View {
        if state?.isLoading == true {
            ProgressView().controlSize(.mini).transition(.opacity)
        } else {
            FaviconView(url: tab.url, size: 16, keepsOnDisk: !isPrivate).transition(.opacity)
        }
    }
}

/// The ✕ on a row: a round fill under the pointer and while pressed, and the keys in its tooltip.
private struct CloseTabButton: View {
    let keys: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(SidebarButtonStyle(shape: Circle(), hovering: hovering))
        .foregroundStyle(.secondary)
        .help(keys.map { Text("Close Tab (\($0))") } ?? Text("Close Tab"))
        .accessibilityLabel("Close Tab")
        .onHover { hovering = $0 }
        .motion(Motion.quick, value: hovering)
    }
}

/// Runs `action` on a middle click inside the view. It watches the window's events instead of
/// sitting over the row, so hover, clicks and drags still reach the row.
struct MiddleClickMonitor: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> MonitorView { MonitorView() }

    func updateNSView(_ view: MonitorView, context: Context) { view.action = action }

    final class MonitorView: NSView {
        var action: (() -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseUp) { [weak self] event in
                let handled = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return handled ? nil : event
            }
        }

        private func handle(_ event: NSEvent) -> Bool {
            // Button 2 is the middle one. Rows scrolled out of sight don't count.
            guard event.buttonNumber == 2, event.window === window, !isHiddenOrHasHiddenAncestor,
                  visibleRect.contains(convert(event.locationInWindow, from: nil)) else { return false }
            action?()
            return true
        }
    }
}

/// A dot of the container's color beside a tab that has sign-ins of its own.
private struct ContainerDot: View {
    let container: TabContainer

    var body: some View {
        Circle()
            .fill((container.color ?? .gray).color)
            .frame(width: 7, height: 7)
            .help(String(localized: "Container: \(container.name)"))
            .accessibilityHidden(true)
    }
}

/// The page of a tab off screen has a message for you. It shows when you open the tab.
struct WaitingDialogDot: View {
    var body: some View {
        Circle()
            .fill(Color.accentColor)
            .frame(width: 7, height: 7)
            .help("This page has a message for you")
            .accessibilityLabel("Has a message")
    }
}
