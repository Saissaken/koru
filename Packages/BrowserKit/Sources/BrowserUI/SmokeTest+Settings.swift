#if DEBUG
import AppKit
import BrowserCore
import Foundation
import WebEngine
import WebKit

/// The Settings window, the system look and the welcome tour.
extension SmokeTest {
    /// Every pane opens from `settings.open`, and the window fits on the screen.
    static func checkSettings(model: BrowserModel) async throws {
        func settings() -> SettingsWindowController? {
            NSApp.windows.lazy.compactMap { $0.windowController as? SettingsWindowController }.first
        }
        for pane in SettingsPane.allCases {
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string(pane.rawValue)]))
            try await waitUntil("Settings shows \(pane.rawValue)") {
                guard let controller = settings() else { return false }
                return controller.window?.isVisible == true && controller.navigation.pane == pane
            }
        }
        guard let navigation = settings()?.navigation else { return try expect(false, "Settings is open") }
        navigation.goBack()
        try expect(navigation.pane == SettingsPane.allCases.dropLast().last, "Settings › Back returns to the previous pane")
        navigation.goForward()
        try expect(navigation.pane == SettingsPane.allCases.last, "Settings › Forward goes ahead again")
        try checkSystemLook()
        guard let window = settings()?.window, let screen = window.screen ?? NSScreen.main else { return try expect(false, "Settings is open") }
        try expect(window.frame.height <= screen.visibleFrame.height, "Settings fits on the screen")
        do {
            try await model.run(CommandInvocation(.settingsOpen, ["pane": .string("nope")]))
            try expect(false, "an unknown pane fails")
        } catch is CommandError {}
        window.close()
    }

    /// Built with the macOS 26 SDK, so a Mac on macOS 26 or later draws Liquid Glass instead of the older look.
    private static func checkSystemLook() throws {
        let sdk = Bundle.main.infoDictionary?["DTSDKName"] as? String ?? ""
        let major = Int(sdk.drop(while: { !$0.isNumber }).prefix(while: \.isNumber)) ?? 0
        try expect(major >= 26, "built with the macOS 26 SDK or later (found \(sdk.isEmpty ? "none" : sdk))")
    }

    /// The welcome tour: a command opens it, Continue walks it, the last page closes it for good.
    static func checkOnboarding(model: BrowserModel) async throws {
        try expect(model.onboarding == nil, "test runs start without the welcome tour")
        try await model.run(CommandInvocation(.onboardingShow))
        try expect(model.onboarding == .welcome && model.commandBar == nil, "Welcome to Koru opens the tour on its first page")
        for _ in model.onboardingSteps.dropLast() { model.moveOnboarding(by: 1) }
        try expect(model.onboarding == .ready, "Continue walks every page")
        model.moveOnboarding(by: 1)
        try expect(model.onboarding == nil && model.settings.hasCompletedOnboarding, "Start Browsing closes the tour for good")
    }
}
#endif
