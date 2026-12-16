import Foundation
import Testing
@testable import BrowserCore

@Suite struct OnboardingTests {
    @Test func cleanInstallShowsTheTour() {
        #expect(BrowserSettings().hasCompletedOnboarding == false)
    }

    @Test func settingsFromBeforeTheTourSkipIt() throws {
        let saved = Data(#"{"sidebarPosition":"leading","isSidebarVisible":true}"#.utf8)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: saved).hasCompletedOnboarding)
    }

    @Test func finishingTheTourIsSaved() throws {
        var settings = BrowserSettings()
        settings.hasCompletedOnboarding = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.hasCompletedOnboarding)
        settings.hasCompletedOnboarding = false
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings)).hasCompletedOnboarding == false)
    }

    @Test func theTourIsACommand() {
        let descriptor = CommandCatalog.builtIn.first { $0.id == .onboardingShow }
        #expect(descriptor?.showsInCommandBar == true)
        #expect(descriptor?.availableToAgents == false)
    }
}
