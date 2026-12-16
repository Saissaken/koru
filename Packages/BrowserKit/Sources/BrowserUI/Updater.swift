import BrowserCore
import Foundation
import Sparkle

/// Keeps the app up to date with Sparkle. Stable builds by default; nightly builds when chosen in Settings.
/// Updates are verified with an EdDSA signature before they're installed.
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    private let channel: () -> UpdateChannel

    init(channel: @escaping () -> UpdateChannel) {
        self.channel = channel
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// After switching channel, look right away instead of waiting for the next scheduled check.
    func channelDidChange() {
        controller?.updater.checkForUpdatesInBackground()
    }

    nonisolated func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        MainActor.assumeIsolated { channel() == .nightly ? ["nightly"] : [] }
    }
}
