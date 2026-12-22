import BrowserCore
import Foundation
import Sparkle

/// Keeps the app up to date with Sparkle. Stable builds by default; nightly builds when chosen in Settings.
/// Updates are verified with an EdDSA signature before they're installed.
/// They download in the background and install when you quit; Koru never restarts on its own.
/// Once one is ready, `onReady` gets its version and a way to restart now.
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    private let channel: () -> UpdateChannel
    private let onReady: (_ version: String, _ restart: @escaping @MainActor () -> Void) -> Void

    init(channel: @escaping () -> UpdateChannel,
         onReady: @escaping (_ version: String, _ restart: @escaping @MainActor () -> Void) -> Void) {
        self.channel = channel
        self.onReady = onReady
        super.init()
        AppRollback.forgetSkipIfUpdated()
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
        // Sparkle asks on the main thread; should it ever not, hop there instead of trapping.
        let nightly = Thread.isMainThread
            ? MainActor.assumeIsolated { channel() == .nightly }
            : DispatchQueue.main.sync { MainActor.assumeIsolated { channel() == .nightly } }
        return nightly ? ["nightly"] : []
    }

    /// After going back a version, the build that went wrong isn't offered again; a newer one is.
    nonisolated func bestValidUpdate(in appcast: SUAppcast, for updater: SPUUpdater) -> SUAppcastItem? {
        guard let left = UserDefaults.standard.string(forKey: AppRollback.skippedBuildKey) else { return nil }
        let comparator = SUStandardVersionComparator()
        let newest = appcast.items
            .filter { UpdateRollback.offers($0.versionString, after: left) }
            .max { comparator.compareVersion($0.versionString, toVersion: $1.versionString) == .orderedAscending }
        return newest ?? SUAppcastItem.empty()
    }

    /// A downloaded update waits for quit. Saying it's handled keeps Sparkle from showing a dialog:
    /// the sidebar shows "Restart to Update" instead.
    nonisolated func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        let install = InstallNow(immediateInstallHandler)
        let version = item.displayVersionString
        // "Restart to Update" shows once the copy to go back to is kept. A Task, not
        // assumeIsolated: it gets to the main thread from any thread Sparkle calls on.
        Task { @MainActor in
            await AppRollback.keepRunningVersion()
            onReady(version) { install.run() }
        }
        return true
    }
}

/// Sparkle calls back on the main thread; this carries its install block there.
private final class InstallNow: @unchecked Sendable {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
