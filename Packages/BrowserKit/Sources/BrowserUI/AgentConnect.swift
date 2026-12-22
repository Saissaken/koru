import AppKit
import BrowserCore
import Foundation

/// "Connect Claude" and "Connect Codex": gives the app a token and adds Koru to its MCP settings.
/// Koru is sandboxed, so the user grants the settings folder once in a standard Open dialog.
/// ChatGPT connects over the internet instead: see `RemoteAgentServer`.
@MainActor
enum AgentConnect {
    /// The `koru` helper inside the app. Agents start it; it forwards MCP to the running app.
    static var helperPath: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/koru").path
    }

    /// The real home folder. In the sandbox, `homeDirectoryForCurrentUser` is the app's container.
    static var homeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func connect(_ kind: AgentClientKind, model: BrowserModel, window: NSWindow?) async throws -> CommandResult {
        guard kind != .chatGPT else { throw CommandError.unavailable("ChatGPT connects through RemoteAgentServer.") }
        let client = model.agents.allow(named: kind.displayName)
        guard let folderName = kind.configFolder, let fileName = kind.configFile else {
            // Claude Code is set up with its own command.
            let command = kind.terminalCommand(helper: helperPath, token: client.token)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            await inform(
                String(localized: "Command copied"),
                String(localized: "Paste it in Terminal and press Return. Claude Code will then see Koru's tools."),
                window: window
            )
            return CommandResult("Copied the command to connect \(kind.displayName).")
        }

        let expected = homeDirectory.appendingPathComponent(folderName, isDirectory: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.canCreateDirectories = false
        panel.directoryURL = expected
        panel.prompt = String(localized: "Allow")
        panel.message = String(localized: "To connect \(kind.displayName), Koru adds itself to its settings in this folder. Click Allow.")
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window { await panel.beginSheetModal(for: window) } else { panel.runModal() }
        guard response == .OK, let folder = panel.url else {
            model.agents.revoke(client.id)
            return CommandResult("Cancelled.")
        }
        guard folder.standardizedFileURL.path == expected.standardizedFileURL.path else {
            model.agents.revoke(client.id)
            await inform(
                String(localized: "That's a different folder"),
                String(localized: "Choose the \(expected.lastPathComponent) folder, the one the dialog opens on. If it doesn't exist, open \(kind.displayName) once first."),
                window: window
            )
            throw CommandError.unavailable("The user chose a different folder.")
        }

        let file = folder.appendingPathComponent(fileName)
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let existing = try? String(contentsOf: file, encoding: .utf8)
        if let existing {
            // Keep a copy, in case the user wants their old settings back.
            try? existing.write(to: folder.appendingPathComponent(fileName + ".koru-backup"), atomically: true, encoding: .utf8)
        }
        let updated = try kind.updatedConfig(existing, helper: helperPath, token: client.token)
        try updated.write(to: file, atomically: true, encoding: .utf8)
        await inform(
            String(localized: "\(kind.displayName) is connected"),
            String(localized: "Quit and reopen \(kind.displayName) to see Koru's tools. Agents work in their own tabs; use Follow Agent or Pause Agents in \(model.commandBarKeys) at any time."),
            window: window
        )
        return CommandResult("Connected \(kind.displayName).")
    }

    static func inform(_ title: String, _ text: String, window: NSWindow?) async {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        if let window { _ = await alert.beginSheetModal(for: window) } else { alert.runModal() }
    }
}
