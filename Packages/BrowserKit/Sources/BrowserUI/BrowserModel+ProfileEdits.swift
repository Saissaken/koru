import BrowserCore
import SwiftUI

/// Commands that change a profile in place: its position and its color.
extension BrowserModel {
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
