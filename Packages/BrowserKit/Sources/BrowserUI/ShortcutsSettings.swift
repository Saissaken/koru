import AppKit
import BrowserCore
import SwiftUI

/// Settings › Keyboard Shortcuts: every command, its keys, and ways to add, remove and reset them.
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

    var body: some View {
        Section {
            TextField("Find", text: $query, prompt: Text("Command or key, like reload or ⌘R"))
                .textFieldStyle(.plain)
        } footer: {
            Text("Click + and press the keys. A key needs ⌘ or ⌃, except F1–F20. Agents and scripts can change keys too, with shortcuts.set.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        Section {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    rowView(row)
                    if let problem, problem.row == row.invocation {
                        Text(problem.text)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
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
            Button("Reset All Shortcuts", role: .destructive) { model.shortcuts.resetAll() }
        } message: {
            Text("Keys you added or removed go back to how Koru ships.")
        }
        .confirmationDialog(
            conflict.map { String(localized: "\($0.chord.symbols) already runs “\(model.shortcutTitle(for: $0.other))”.") } ?? "",
            isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
            presenting: conflict
        ) { conflict in
            Button(String(localized: "Use It for “\(conflict.target.title)”")) {
                try? model.shortcuts.add(conflict.chord, to: conflict.target.invocation, takingOver: true)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("A key can run only one command.")
        }
        .onDisappear { stopRecording() }
    }

    private func rowView(_ row: ShortcutRow) -> some View {
        let keys = model.shortcuts.chords(for: row.invocation)
        return HStack(spacing: 8) {
            Image(systemName: row.symbol)
                .frame(width: 18)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                if let subtitle = row.subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            ForEach(keys, id: \.self) { chord in
                KeyCap(chord: chord) { model.shortcuts.remove(chord, from: row.invocation) }
            }
            if recording == row.invocation {
                Text("Press keys…")
                    .font(.system(size: 12))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
                Button("Cancel") { stopRecording() }
                    .buttonStyle(.borderless)
            } else {
                Button { startRecording(row) } label: { Image(systemName: "plus.circle") }
                    .buttonStyle(.borderless)
                    .help("Add Shortcut")
            }
            Button { model.shortcuts.reset(row.invocation) } label: { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(.borderless)
                .help("Reset to Default")
                .opacity(model.shortcuts.isChanged(row.invocation) ? 1 : 0)
                .disabled(!model.shortcuts.isChanged(row.invocation))
        }
    }

    private func startRecording(_ row: ShortcutRow) {
        problem = nil
        recording = row.invocation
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
            try? model.shortcuts.add(chord, to: row.invocation)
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
                .font(.system(size: 12, design: .rounded))
            if hovering {
                Button(action: remove) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Remove Shortcut")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.quaternary))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(chord.symbols)
        .accessibilityAction(named: Text("Remove Shortcut"), remove)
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
