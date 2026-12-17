import BrowserCore
import FeatureKit
import Foundation

/// Commands that change a setting, a feature or the update channel.
extension BrowserModel {
    /// Runs one settings command.
    func runSettingCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .settingsSearchEngine:
            let key = invocation.string("engine") ?? ""
            guard let engine = SearchEngine.builtIn.first(where: { $0.id.caseInsensitiveCompare(key) == .orderedSame }) else {
                throw CommandError.invalidValue("search engine", key)
            }
            settings.searchEngine = engine
        case .settingsHibernation:
            let minutes = invocation.integer("minutes") ?? -1
            guard Hibernation.choices.contains(minutes) else { throw CommandError.invalidValue("number of minutes", String(minutes)) }
            settings.hibernateAfterMinutes = minutes
        case .settingsConfirmQuit:
            settings.confirmsQuit = invocation.boolean("enabled") ?? !settings.confirmsQuit
            return CommandResult(settings.confirmsQuit ? "⌘Q asks before quitting." : "⌘Q quits right away.")
        case .settingsSwipeNavigation:
            settings.swipesBetweenPages = invocation.boolean("enabled") ?? !settings.swipesBetweenPages
            return CommandResult(settings.swipesBetweenPages ? "Swipe goes back and forward." : "Swipe is off.")
        case .settingsHandoff:
            settings.handsOffPages = invocation.boolean("enabled") ?? !settings.handsOffPages
            return CommandResult(settings.handsOffPages ? "The current tab shows up on your iPhone and iPad." : "Handoff is off.")
        case .settingsSidebarPageColor:
            settings.sidebarUsesPageColor = invocation.boolean("enabled") ?? !settings.sidebarUsesPageColor
            return CommandResult(settings.sidebarUsesPageColor ? "The sidebar takes the color of the page in front." : "The sidebar shows the profile's color.")
        case .settingsHTTPSUpgrade:
            settings.upgradesToHTTPS = invocation.boolean("enabled") ?? !settings.upgradesToHTTPS
            return CommandResult(settings.upgradesToHTTPS ? "http:// addresses try HTTPS first." : "http:// addresses load as they are.")
        case .settingsFingerprintingProtection:
            settings.protectsFromFingerprinting = invocation.boolean("enabled") ?? !settings.protectsFromFingerprinting
            return CommandResult(settings.protectsFromFingerprinting
                ? "Fingerprinting protection is on from the next page you load. Some sites may break."
                : "Fingerprinting protection is off from the next page you load.")
        case .onboardingShow:
            showOnboarding()
        case .featuresList:
            return try .json(features.map { FeatureInfo(id: $0.id, name: $0.displayName, summary: $0.summary, isEnabled: isEnabled($0)) })
        case .featuresToggle:
            let key = invocation.string("feature") ?? ""
            guard let feature = features.first(where: { $0.id == key }) else { throw CommandError.invalidValue("feature", key) }
            setEnabled(feature, invocation.boolean("enabled") ?? !isEnabled(feature))
        case .updatesChannel:
            let key = invocation.string("channel") ?? ""
            guard let channel = UpdateChannel(rawValue: key.lowercased()) else { throw CommandError.invalidValue("channel", key) }
            settings.updateChannel = channel
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
        return CommandResult()
    }
}

extension BrowserModel {
    static let settingCommands = [
        CommandRunner([.settingsSearchEngine, .settingsHibernation, .settingsConfirmQuit, .settingsSwipeNavigation, .settingsHandoff, .settingsSidebarPageColor, .settingsHTTPSUpgrade, .settingsFingerprintingProtection, .onboardingShow, .featuresList, .featuresToggle, .updatesChannel]) { model, invocation, _ in try model.runSettingCommand(invocation) },
    ]
}
