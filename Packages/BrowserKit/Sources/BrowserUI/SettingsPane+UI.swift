import BrowserCore
import SwiftUI

extension SettingsPane {
    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .appearance: String(localized: "Appearance")
        case .shortcuts: String(localized: "Keyboard Shortcuts")
        case .profiles: String(localized: "Profiles")
        case .websites: String(localized: "Websites")
        case .privacy: String(localized: "Privacy")
        case .performance: String(localized: "Performance")
        case .features: String(localized: "Features")
        case .extensions: String(localized: "Extensions")
        case .agents: String(localized: "Agents")
        case .updates: String(localized: "Updates")
        }
    }

    /// The shorter name the sidebar shows, as System Settings says Keyboard there; the pane's
    /// header and window keep the full title.
    var sidebarTitle: String {
        self == .shortcuts ? String(localized: "Keyboard", comment: "Settings sidebar name of the Keyboard Shortcuts pane") : title
    }

    var summary: String {
        switch self {
        case .general: String(localized: "Search, how websites see Koru, and quitting.")
        case .appearance: String(localized: "Place the sidebar and choose when it shows.")
        case .shortcuts: String(localized: "Give any command the keys you like, or take keys away.")
        case .profiles: String(localized: "Keep work and personal browsing apart, each with its own sign-ins and tabs.")
        case .websites: String(localized: "Choose which sites may use your camera, microphone, location and notifications, clear what they stored, and see the pages Koru watches.")
        case .privacy: String(localized: "Protect from fingerprinting, and see the crash reports kept on this Mac.")
        case .performance: String(localized: "Let tabs you aren't using sleep to save memory and battery.")
        case .features: String(localized: "Turn optional parts of Koru on or off.")
        case .extensions: String(localized: "Add Chrome extensions from the Chrome Web Store or from files.")
        case .agents: String(localized: "Let AI apps browse for you in the background, with your sign-ins.")
        case .updates: String(localized: "Choose which builds Koru installs and check for a new one.")
        }
    }

    var color: Color {
        switch tint {
        case "indigo": .indigo
        case "blue": .blue
        case "green": .green
        case "orange": .orange
        case "purple": .purple
        case "teal": .teal
        case "pink": .pink
        case "red": .red
        case "mint": .mint
        case "cyan": .cyan
        default: .gray
        }
    }
}
