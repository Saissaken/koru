#if DEBUG
import AppKit
import BrowserCore
import Foundation

/// The order of the smoke test's areas, and one area alone with `-SmokeOnly <area>`.
extension SmokeTest {
    /// Areas `-SmokeOnly` can run alone. Each starts from any state and closes what it opens.
    private static let areas: [String: @MainActor (BrowserModel) async throws -> Void] = [
        "cpuWatch": { try await checkCPUWatch(model: $0) },
        "trackingPrevention": { try await checkTrackingPrevention(model: $0) },
        "fingerprinting": { try await checkFingerprinting(model: $0) },
        "agentDialogs": { try await checkAgentDialogs(model: $0) },
        "backgroundDialogs": { try await checkBackgroundDialogs(model: $0) },
        "fullScreenInPage": { try await checkFullScreenInPage(model: $0) },
        "videoSpeed": { try await checkVideoSpeed(model: $0) },
        "features": { try await checkFeatures(model: $0) },
        "sleepingCopy": { try await checkSleepingCopy(model: $0) },
        "webRTC": { try await checkWebRTCProtection(model: $0) },
        "sidebarFits": { try await checkSidebarFits(model: $0) },
        "sidebarDrag": { try await checkSidebarDrag(model: $0) },
        "windows": { try await checkWindows(model: $0) },
        "appReset": { _ in try await checkAppReset() },
        "rollbackHandover": { _ in try await checkRollbackHandover() },
        "viewer": { try await checkViewer(model: $0) },
    ]

    static func run(model: BrowserModel, agentServer: AgentServer) {
        Task { @MainActor in
            diagnosticsModel = model
            do {
                // Some areas alone, to check them on a Mac without the whole run: `-SmokeOnly cpuWatch,fingerprinting`.
                if let only = UserDefaults.standard.string(forKey: "SmokeOnly") {
                    for name in only.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                        guard let area = areas[name] else { throw Failure(description: "no smoke area named \(name)") }
                        try await area(model)
                    }
                    say("SMOKE OK")
                    exit(0)
                }
                try await check(model: model)
                try await checkWindowChrome(model: model)
                try await checkAgents(model: model, server: agentServer)
                try await checkAgentProfile(model: model)
                try checkWhatsNew(model: model)
                try await checkOnboarding(model: model)
                try await checkReleaseNotesLook(model: model)
                try await checkPageTools(model: model)
                try await checkAgentDialogs(model: model)
                try await checkBackgroundDialogs(model: model)
                try await checkFindAndPDF(model: model)
                try await checkSidebarFits(model: model)
                try await checkSidebarDrag(model: model)
                try await checkPrivate(model: model)
                try await checkWindows(model: model)
                try await checkHTTPSUpgrade(model: model)
                try await checkFingerprinting(model: model)
                try await checkDeveloper(model: model)
                try await checkHostilePage(model: model)
                try await checkSensitiveForms(model: model)
                try await checkSiteSecurity(model: model)
                try await checkWebCompatibility(model: model)
                try await checkWebPlatform(model: model)
                try await checkAssistant(model: model)
                try await checkCPUWatch(model: model)
                try await checkFullScreenInPage(model: model)
                try await checkVideoSpeed(model: model)
                try await checkSleepingCopy(model: model)
                try await checkViewer(model: model)
                say("SMOKE OK")
                exit(0)
            } catch {
                say("SMOKE FAILED: \(error)")
                exit(1)
            }
        }
    }
}
#endif
