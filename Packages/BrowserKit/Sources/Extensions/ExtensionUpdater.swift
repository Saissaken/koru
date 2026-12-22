import BrowserCore
import Foundation

/// When an install asks you before it changes anything.
enum InstallPrompt {
    /// Always: you asked for this install.
    case always
    /// Only when an update asks for more permissions or sites than the installed version.
    case whenAccessGrows
    /// Never: an update that asks for more waits until you check for updates yourself.
    case never
}

/// An update that asks for more access, found by the daily check, when nobody is asked.
struct UpdateNeedsApproval: Error {
    let name: String
}

// Extensions installed from the Chrome Web Store are kept up to date as Chrome does: Koru asks the
// store's update service once a day, and on `extensions.checkUpdates`. A newer version is downloaded
// and checked like any install from the store (its signatures and id), and replaces the old one in
// place: the extension keeps its id, so its data, whether it's on and what you allowed stay.
extension ExtensionsFeature {
    /// Every hour, checks whether a day has passed since the last update check.
    func scheduleUpdateChecks() -> Task<Void, Never> {
        Task { [weak self] in
            // Not while Koru is still starting.
            try? await Task.sleep(for: .seconds(60))
            while !Task.isCancelled {
                guard let self else { return }
                if state.preferences.updateCheckIsDue(at: Date()) {
                    _ = try? await checkForUpdates(prompt: .never)
                }
                try? await Task.sleep(for: .seconds(60 * 60))
            }
        }
    }

    /// Asks the store for newer versions of the extensions installed from it, and installs them.
    func checkForUpdates(prompt: InstallPrompt) async throws -> CommandResult {
        let fromStore = state.installed.extensions.filter(\.isFromWebStore)
        let request = ChromeWebStore.updateCheckURL(for: fromStore.map { (id: $0.id, version: $0.version) },
                                                    chromeVersion: ChromeWebStore.chromeVersion())
        guard let request else { return CommandResult("No extension is installed from the Chrome Web Store.") }
        let (data, response) = try await URLSession.shared.data(from: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw CommandError.unavailable("The Chrome Web Store didn't answer (HTTP \(status)). Try again later.")
        }
        state.preferences.lastUpdateCheck = Date()
        savePreferences()

        var updated: [String] = []
        var waiting: [String] = []
        var failed: [String] = []
        for id in ChromeWebStore.updates(for: fromStore, offered: ChromeWebStore.offeredVersions(in: data)) {
            let name = fromStore.first { $0.id == id }?.name ?? id
            do {
                let installed = try await install(from: .webStore(id), prompt: prompt)
                updated.append("\(installed.name) \(installed.version)")
            } catch is UpdateNeedsApproval {
                waiting.append(name)
            } catch {
                failed.append("\(name) (\((error as? CustomStringConvertible)?.description ?? error.localizedDescription))")
            }
        }

        var lines: [String] = []
        if !updated.isEmpty { lines.append("Updated \(updated.joined(separator: ", ")).") }
        if !waiting.isEmpty {
            lines.append("\(waiting.joined(separator: ", ")) asks for more access: run Check for Extension Updates to review it.")
        }
        if !failed.isEmpty { lines.append("Couldn't update \(failed.joined(separator: ", ")).") }
        if lines.isEmpty { return CommandResult("Every extension from the Chrome Web Store is up to date.") }
        let summary = lines.joined(separator: " ")
        // Found while nobody asked: Settings › Extensions shows it.
        if prompt == .never, !waiting.isEmpty || !failed.isEmpty { state.message = summary }
        return CommandResult(summary)
    }
}
