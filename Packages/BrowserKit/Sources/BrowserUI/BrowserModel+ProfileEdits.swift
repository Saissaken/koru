import AppKit
import BrowserCore
import SwiftUI

/// Profile commands: list, switch, create, rename, delete, and change a profile in place (its position and its color).
extension BrowserModel {
    /// Runs one profile command.
    func runProfileCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .profilesList:
            return try .json(profiles.profiles.map { profileInfo($0) })
        case .profilesSwitch:
            let key = invocation.string("profile") ?? ""
            guard let profile = profiles.find(key) else { throw CommandError.invalidValue("profile", key) }
            switchProfile(to: profile.id)
        case .profilesMove, .profilesSetColor:
            return try runProfileEdit(invocation)
        case .profilesNew:
            addProfile()
            if let name = ProfileList.cleanedName(invocation.string("name")) {
                updateProfile(profiles.activeID) { $0.name = name }
            }
            return try .json(profileInfo(activeProfile))
        case .profilesSwitchPosition:
            let position = try position(invocation)
            guard profiles.profiles.indices.contains(position) else { throw CommandError.unavailable("There is no profile \(position + 1).") }
            switchProfile(position: position)
        case .profilesNext, .profilesPrevious:
            let step = invocation.id == .profilesNext ? 1 : -1
            guard switchProfile(step: step) else {
                throw CommandError.unavailable(step > 0 ? "This is the last profile." : "This is the first profile.")
            }
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }

    func runProfileEdit(_ invocation: CommandInvocation) throws -> CommandResult {
        let key = invocation.string("profile")
        let profile: Profile
        if let key {
            guard let found = profiles.find(key) else { throw CommandError.invalidValue("profile", key) }
            profile = found
        } else if invocation.id == .profilesSetColor {
            profile = activeProfile
        } else {
            throw CommandError.invalidValue("profile", "")
        }
        switch invocation.id {
        case .profilesMove:
            moveProfile(profile.id, to: try index(invocation, count: profiles.profiles.count))
        case .profilesSetColor:
            let name = invocation.string("color") ?? ""
            guard let color = ProfileColor.parse(name) else { throw CommandError.invalidValue("color", name) }
            updateProfile(profile.id) { $0.color = color }
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
        return try .json(profiles.profiles.map { profileInfo($0) })
    }

    /// ⌘T's colors for the active profile: every one but the current, and None once it has one.
    var profileColorChoices: [CommandChoice] {
        let current = activeProfile.color
        let colors = ProfileColor.allCases.filter { $0 != current }.map {
            CommandChoice(.string($0.rawValue), title: $0.displayName, keywords: [$0.rawValue])
        }
        return current == nil ? colors : [CommandChoice(.string("none"), title: String(localized: "No Color"), keywords: ["none", "clear"])] + colors
    }
}

extension ProfileColor {
    var color: Color {
        switch self {
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .indigo: .indigo
        case .brown: .brown
        case .gray: .gray
        }
    }

    var displayName: String {
        switch self {
        case .blue: String(localized: "Blue")
        case .purple: String(localized: "Purple")
        case .pink: String(localized: "Pink")
        case .red: String(localized: "Red")
        case .orange: String(localized: "Orange")
        case .yellow: String(localized: "Yellow")
        case .green: String(localized: "Green")
        case .mint: String(localized: "Mint")
        case .teal: String(localized: "Teal")
        case .indigo: String(localized: "Indigo")
        case .brown: String(localized: "Brown")
        case .gray: String(localized: "Gray")
        }
    }
}

extension BrowserModel {
    static let profileCommands = [
        CommandRunner([.profilesList, .profilesSwitch, .profilesMove, .profilesSetColor, .profilesNew, .profilesSwitchPosition, .profilesNext, .profilesPrevious]) { model, invocation, _ in try model.runProfileCommand(invocation) },
        CommandRunner([.profilesRename]) { model, invocation, _ in try await model.runProfileRename(invocation) },
        CommandRunner([.profilesDelete]) { model, invocation, _ in try await model.runProfileDelete(invocation) },
    ]

    /// `profiles.rename`: a new name for a profile, the active one by default. Without a name, asks in a sheet.
    private func runProfileRename(_ invocation: CommandInvocation) async throws -> CommandResult {
        let profile = try invocation.string("profile").map(findProfile) ?? activeProfile
        var typed = invocation.string("name")
        if typed == nil {
            guard let asked = await askForProfileName(profile) else { return CommandResult(String(localized: "Cancelled.")) }
            typed = asked
        }
        guard let name = ProfileList.cleanedName(typed) else { throw CommandError.invalidValue("name", typed ?? "") }
        updateProfile(profile.id) { $0.name = name }
        return CommandResult(String(localized: "Renamed the profile to \(name)."))
    }

    /// `profiles.delete`: the profile with its tabs and website data. The person confirms first
    /// (`CommandConfirmation`); agents can't run it.
    private func runProfileDelete(_ invocation: CommandInvocation) async throws -> CommandResult {
        let profile = try findProfile(invocation.string("profile") ?? "")
        guard profiles.profiles.count > 1 else { throw CommandError.unavailable("The last profile can't be deleted.") }
        // The private window sits on the active profile; it can't go away under it.
        if isPrivate, profile.id == profiles.activeID { throw CommandError.unavailable(PrivateBrowsing.refusal) }
        await deleteProfile(profile.id)
        return CommandResult(String(localized: "Deleted \(profile.name)."))
    }

    /// ⌘T's profiles to delete: every one, while more than one is left.
    var profileDeleteChoices: [CommandChoice] {
        guard profiles.profiles.count > 1 else { return [] }
        return profiles.profiles.map {
            CommandChoice(.string($0.id.uuidString), title: String(localized: "Delete \($0.name)…"), keywords: [$0.name])
        }
    }

    /// The new name, typed in a sheet over the window. Nil when cancelled.
    private func askForProfileName(_ profile: Profile) async -> String? {
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename \(profile.name)")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = profile.name
        field.placeholderString = String(localized: "Name")
        field.setAccessibilityLabel(String(localized: "Profile Name"))
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Rename"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        commandBar = nil
        NSApp.activate()
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow { await alert.beginSheetModal(for: window) } else { alert.runModal() }
        return response == .alertFirstButtonReturn ? field.stringValue : nil
    }
}
