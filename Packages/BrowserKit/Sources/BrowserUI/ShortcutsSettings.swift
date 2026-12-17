import AppKit
import BrowserCore
import SwiftUI

/// Settings › Keyboard Shortcuts: every command, its keys, and ways to add, remove and reset them.
/// Every change runs a `shortcuts.*` command, like the command bar, MCP and the CLI.
struct ShortcutsSettings: View {
    let model: BrowserModel
    @State private var query = ""
    /// The row waiting for a key press.
    @State private var recording: CommandInvocation?
    @State private var recorder = KeyRecorder()
    /// Why the last key couldn't be added, shown under its row.
    @State private var problem: (row: CommandInvocation, text: String)?
    @State private var conflict: Conflict?
    @State private var confirmingResetAll = false

    private struct Conflict: Identifiable {
        var chord: KeyChord
        var target: ShortcutRow
        var other: CommandInvocation
        var id: String { chord.text }
    }

    /// Rows of one command area, like Tabs or Downloads, in the order of the command list.
    private struct ShortcutGroup: Identifiable {
        var id: String
        var rows: [ShortcutRow]
    }

    private var rows: [ShortcutRow] {
        let all = model.shortcutRows
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return all }
        return all.filter { row in
            let keys = model.shortcuts.chords(for: row.invocation)
            let haystack = ([row.title, row.subtitle ?? "", row.invocation.id.rawValue] + keys.map(\.symbols) + keys.map(\.text))
                .joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private var groups: [ShortcutGroup] {
        var groups: [ShortcutGroup] = []
        for row in rows {
            let area = Self.area(of: row.invocation.id)
            if let index = groups.firstIndex(where: { $0.id == area }) {
                groups[index].rows.append(row)
            } else {
                groups.append(ShortcutGroup(id: area, rows: [row]))
            }
        }
        return groups
    }

    var body: some View {
        Section {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Find Shortcut", text: $query, prompt: Text("Command or key, like reload or ⌘R"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text("Clear Search"))
                        .help("Clear Search")
                }
            }
        } footer: {
            Text("Click + and press the new keys, or Esc to cancel. Shortcuts need ⌘ or ⌃, except F1–F20.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        let visible = groups
        if visible.isEmpty {
            Section {
                ContentUnavailableView.search(text: query)
            }
        }
        ForEach(visible) { group in
            Section {
                ForEach(group.rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        rowView(row)
                        if let problem, problem.row == row.invocation {
                            Text(problem.text)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                }
            } header: {
                Text(Self.areaTitle(group.id))
            }
        }
        Section {
            HStack {
                Spacer()
                Button("Reset All Shortcuts…") { confirmingResetAll = true }
                    .disabled(model.shortcuts.changed.isEmpty)
            }
        }
        .confirmationDialog("Reset every shortcut to Koru's defaults?", isPresented: $confirmingResetAll) {
            Button("Reset All Shortcuts", role: .destructive) { model.perform(CommandInvocation(.shortcutsReset)) }
        } message: {
            Text("Keys you added or removed go back to how Koru ships.")
        }
        .confirmationDialog(
            conflict.map { String(localized: "Use \($0.chord.symbols) for “\($0.target.title)”?") } ?? "",
            isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
            presenting: conflict
        ) { conflict in
            Button(String(localized: "Use It for “\(conflict.target.title)”")) {
                runShortcut(.shortcutsSet, for: conflict.target.invocation,
                            ["key": .string(conflict.chord.text), "takeOver": .boolean(true)])
            }
            Button("Cancel", role: .cancel) {}
        } message: { conflict in
            Text("It already runs “\(model.shortcutTitle(for: conflict.other))”, and a key can run only one command.")
        }
        .onDisappear { stopRecording() }
    }

    private func rowView(_ row: ShortcutRow) -> some View {
        let keys = model.shortcuts.chords(for: row.invocation)
        return HStack(spacing: 8) {
            Image(systemName: row.symbol)
                .frame(width: 18)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                if let subtitle = row.subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            ForEach(keys, id: \.self) { chord in
                KeyCap(chord: chord) { runShortcut(.shortcutsRemove, for: row.invocation, ["key": .string(chord.text)]) }
            }
            if recording == row.invocation {
                Text("Press keys…")
                    .font(.callout)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
                Button("Cancel") { stopRecording() }
                    .buttonStyle(.borderless)
            } else {
                Button { startRecording(row) } label: { Image(systemName: "plus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(Text("Add Shortcut for \(row.title)"))
                    .help("Add Shortcut")
            }
            // Left out, not hidden, when there's nothing to reset, so VoiceOver doesn't read it;
            // the frame keeps the row's keys where they are.
            Group {
                if model.shortcuts.isChanged(row.invocation) {
                    Button { runShortcut(.shortcutsReset, for: row.invocation) } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Reset \(row.title)"))
                        .help("Reset to Default")
                } else {
                    Color.clear
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 18, height: 18)
        }
    }

    /// Runs a `shortcuts.*` command for one row: its command id, and its arguments as JSON.
    private func runShortcut(_ id: CommandID, for target: CommandInvocation, _ extra: [String: CommandValue] = [:]) {
        var arguments = extra
        arguments["command"] = .string(target.id.rawValue)
        if !target.arguments.isEmpty, let data = try? JSONEncoder().encode(target.arguments) {
            arguments["arguments"] = .string(String(decoding: data, as: UTF8.self))
        }
        model.perform(CommandInvocation(id, arguments))
    }

    private func startRecording(_ row: ShortcutRow) {
        problem = nil
        recording = row.invocation
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: String(localized: "Press the new shortcut for \(row.title)"),
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        recorder.start { chord in
            recording = nil
            if let chord { add(chord, to: row) }
        }
    }

    private func stopRecording() {
        recorder.stop()
        recording = nil
    }

    private func add(_ chord: KeyChord, to row: ShortcutRow) {
        switch model.shortcuts.problem(adding: chord, to: row.invocation) {
        case .conflict(_, let other)?:
            conflict = Conflict(chord: chord, target: row, other: other)
        case .reserved(_, let use)?:
            problem = (row.invocation, String(localized: "\(chord.symbols) is kept for \(use)."))
        case .needsModifier?, .invalidChord?:
            problem = (row.invocation, String(localized: "Add ⌘ or ⌃ to \(chord.symbols), so it doesn't get in the way of typing."))
        case nil:
            runShortcut(.shortcutsSet, for: row.invocation, ["key": .string(chord.text)])
        }
    }

    /// The command area a row belongs to: its command id up to the first dot, like `tabs`.
    private static func area(of id: CommandID) -> String {
        String(id.rawValue.prefix { $0 != "." })
    }

    /// A section title for a command area, in sentence case like the rest of Settings.
    private static func areaTitle(_ area: String) -> String {
        switch area {
        case "tabs": String(localized: "Tabs")
        case "page": String(localized: "Page")
        case "favorites": String(localized: "Favorites")
        case "history": String(localized: "History")
        case "sidebar": String(localized: "Sidebar")
        case "split": String(localized: "Split view")
        case "profiles": String(localized: "Profiles")
        case "sites": String(localized: "Sites in profiles")
        case "settings": String(localized: "Settings")
        case "features": String(localized: "Features")
        case "updates": String(localized: "Updates")
        case "diagnostics": String(localized: "Crash reports")
        case "agents": String(localized: "Agents")
        case "app": String(localized: "Koru")
        case "adblock": String(localized: "Ad blocking")
        case "darkPages": String(localized: "Dark pages")
        case "permissions": String(localized: "Website permissions")
        case "userAgent": String(localized: "Browser identity")
        case "downloads": String(localized: "Downloads")
        case "shortcuts": String(localized: "Keyboard shortcuts")
        case "site": String(localized: "Site security")
        case "cookieBanners": String(localized: "Cookie banners")
        case "import": String(localized: "Import")
        case "commands": String(localized: "Help")
        default: area.prefix(1).uppercased() + area.dropFirst()
        }
    }
}

/// One key, drawn like a keycap. Hovering shows a button that removes it.
private struct KeyCap: View {
    let chord: KeyChord
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 3) {
            Text(chord.symbols)
                .font(.system(.callout, design: .rounded))
            if hovering {
                Button(action: remove) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Remove \(chord.symbols)"))
                    .help("Remove Shortcut")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous).fill(.quaternary))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(chord.symbols)
        .accessibilityAction(named: Text("Remove \(chord.symbols)"), remove)
    }
}

/// Catches the next key press for the shortcut being recorded, before menus and the page see it.
/// Escape alone cancels.
@MainActor
final class KeyRecorder {
    private var monitor: Any?

    func start(_ done: @escaping @MainActor (KeyChord?) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                let chord = KeyChord(event: event)
                let cancelled = chord.map { $0.key == "escape" && $0.modifiers.isEmpty } ?? false
                guard chord != nil else { return }
                self?.stop()
                done(cancelled ? nil : chord)
            }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
