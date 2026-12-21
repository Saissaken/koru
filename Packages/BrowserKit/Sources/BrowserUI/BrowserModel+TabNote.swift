import AppKit
import BrowserCore
import Foundation

/// `tabs.setNote`: a note on a tab, kept with it and shown in its sidebar row (`TabNote` in BrowserCore).
extension BrowserModel {
    static let tabNoteCommands = [
        CommandRunner([.tabsSetNote]) { model, invocation, _ in try await model.setTabNote(invocation) },
    ]

    private func setTabNote(_ invocation: CommandInvocation) async throws -> CommandResult {
        let id = try invocation.string("id").map(tabID) ?? requireSelected()
        guard let tab = tabs.tab(id) else { throw CommandError.invalidValue("tab id", invocation.string("id") ?? "") }
        var typed = invocation.string("note")
        if typed == nil {
            guard let asked = await askForTabNote(tab) else { return CommandResult(String(localized: "Cancelled.")) }
            typed = asked
        }
        let note = TabNote.cleaned(typed)
        let target = session
        target.tabs.update(id) { $0.note = note }
        target.scheduleSave()
        return CommandResult(note == nil ? String(localized: "Removed the note.") : String(localized: "Saved the note."))
    }

    /// The note, typed in a sheet over the window. Nil when cancelled; empty removes the note.
    private func askForTabNote(_ tab: Tab) async -> String? {
        let alert = NSAlert()
        alert.messageText = tab.note == nil ? String(localized: "Add a Note to Tab") : String(localized: "Edit the Tab's Note")
        alert.informativeText = tab.displayTitle
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 60))
        field.stringValue = tab.note ?? ""
        field.placeholderString = String(localized: "Why this tab is open")
        field.usesSingleLineMode = false
        field.cell?.wraps = true
        field.setAccessibilityLabel(String(localized: "Note"))
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        commandBar = nil
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow { await alert.beginSheetModal(for: window) } else { alert.runModal() }
        return response == .alertFirstButtonReturn ? field.stringValue : nil
    }
}
