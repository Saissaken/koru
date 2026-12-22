import BrowserCore
import Foundation

/// The window's sidebar, the app (what's new, default browser), undo and help.
extension BrowserModel {
    static let appCommands = [
        CommandRunner([.sidebarToggle, .sidebarSwitchSide, .sidebarSetWidth, .sidebarShowIcons, .appWhatsNew, .appReleaseNotes,
                       .appMakeDefaultBrowser, .toastUndo, .shortcutsShow, .commandsList]) { model, invocation, source in
            try await model.runAppCommand(invocation, model.commandContext(for: source))
        },
    ]

    /// Agents get the release notes as text; nothing opens on screen (AR-02).
    private func runAppCommand(_ invocation: CommandInvocation, _ context: CommandContext) async throws -> CommandResult {
        switch invocation.id {
        case .sidebarToggle:
            settings.isSidebarVisible.toggle()
        case .sidebarSwitchSide:
            settings.sidebarPosition = settings.sidebarPosition == .leading ? .trailing : .leading
        case .sidebarSetWidth: return setSidebarWidth(invocation)
        case .sidebarShowIcons: return showSidebarIcons(invocation)
        case .appWhatsNew:
            return showWhatsNew(onScreen: !context.isAgent)
        case .appReleaseNotes:
            return showReleaseNotes(onScreen: !context.isAgent)
        case .appMakeDefaultBrowser:
            return try await makeDefaultBrowser()
        case .toastUndo:
            try undoFromToast()
        case .shortcutsShow:
            return try await run(CommandInvocation(.settingsOpen, ["pane": .string(SettingsPane.shortcuts.rawValue)]))
        case .commandsList:
            return try .json(commands.descriptors.map(CommandInfo.init))
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    /// `sidebar.showIcons`: icons only, or names, or the other one without `on`.
    private func showSidebarIcons(_ invocation: CommandInvocation) -> CommandResult {
        settings.sidebarShowsIcons = invocation.boolean("on") ?? !settings.sidebarShowsIcons
        if settings.sidebarShowsIcons { settings.isSidebarVisible = true }
        return CommandResult(settings.sidebarShowsIcons ? String(localized: "Sidebar shows icons.") : String(localized: "Sidebar shows names."))
    }

    /// `sidebar.setWidth`: the width in points, or the default without one.
    private func setSidebarWidth(_ invocation: CommandInvocation) -> CommandResult {
        // A width unfolds a sidebar showing icons.
        settings.sidebarShowsIcons = false
        settings.sidebarWidth = invocation.integer("width").map(Double.init) ?? BrowserSettings.defaultSidebarWidth
        return CommandResult(String(localized: "Sidebar width: \(Int(settings.sidebarWidth)) points."))
    }
}
