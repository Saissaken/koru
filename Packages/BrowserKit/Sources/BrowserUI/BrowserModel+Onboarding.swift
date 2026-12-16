import BrowserCore
import Foundation

/// The pages of the welcome tour, in order.
public enum OnboardingStep: Int, CaseIterable, Sendable {
    case welcome, bringTabs, commandBar, sidebar, calm, agents, ready
}

/// The welcome tour: shown once on a clean install, again from ⌘T "Welcome to Koru".
extension BrowserModel {
    public func showOnboarding() {
        commandBar = nil
        onboarding = .welcome
    }

    /// The pages this Mac gets: "Bring your tabs" only when another browser was found.
    var onboardingSteps: [OnboardingStep] {
        OnboardingStep.allCases.filter { $0 != .bringTabs || !importOffer.isEmpty || isImporting }
    }

    func moveOnboarding(by step: Int) {
        guard let current = onboarding else { return }
        let steps = onboardingSteps
        let next = (steps.firstIndex(of: current) ?? 0) + step
        if steps.indices.contains(next) {
            onboarding = steps[next]
        } else if next >= steps.count {
            finishOnboarding()
        }
    }

    /// Done or skipped: never shown again by itself. With no tab open, ⌘T comes up next,
    /// once the tour has faded, so the first thing you do is the thing the tour taught.
    func finishOnboarding() {
        onboarding = nil
        settings.hasCompletedOnboarding = true
        guard tabs.isEmpty else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard let self, self.onboarding == nil, self.tabs.isEmpty else { return }
            self.newTab()
        }
    }
}
