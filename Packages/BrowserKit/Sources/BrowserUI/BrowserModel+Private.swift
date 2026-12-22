import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Private browsing (⌘⇧N): the window shows a session that is never written to disk instead of
/// the active profile. It has its own non-persistent website data store, keeps no history, saves no
/// tabs, keeps site permissions in memory and refuses notifications. It isn't a profile, so it is
/// never in Profiles.json, and agents never see it: their commands keep working in the profiles.
extension BrowserModel {
    /// True while the window shows the private session.
    /// The private session shows in the window that opened it.
    public var isPrivate: Bool { privateSession != nil && frontWindow?.isPrivate != false }

    /// Starts browsing privately, or goes on if already private, and opens the command bar for a first page.
    public func openPrivate() {
        // One private session: a window behind that shows it comes in front.
        if privateSession != nil, let other = windows.first(where: { $0.isPrivate && $0 !== frontWindow }) { return focus(other) }
        if privateSession == nil {
            // The directory is never read or written: an ephemeral session only lives in memory.
            let session = ProfileSession(profileID: UUID(), directory: FileManager.default.temporaryDirectory, isEphemeral: true)
            let enabled = enabledFeatures
            session.install(enabled)
            watchDownloads(of: session)
            watchMedia(of: session)
            connectPasskeyNotice(session)
            privateSession = session
            frontWindow?.isPrivate = true
        }
        openCommandBar(.newTab)
    }

    /// Leaves private browsing and discards its tabs, cookies and site data. False if it wasn't open.
    @discardableResult
    public func closePrivate() -> Bool {
        guard let session = privateSession else { return false }
        commandBar = nil
        // A new private window starts unlocked.
        lockedTargets.remove(.privateWindow)
        session.discardAllPages()
        // The store is in memory and goes away with its last page; clear it anyway, in case WebKit keeps it a while.
        session.dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
        WebEngine.forgetPrivateHTTPFallbacks()
        try? FileManager.default.removeItem(at: Self.privateStorage(for: session.profileID))
        privateSession = nil
        for window in windows { window.isPrivate = false }
        showFrontWindowSelection()
        if tabs.isEmpty { openCommandBar(.newTab) }
        return true
    }

    func runPrivateCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .privateOpen:
            openPrivate()
            return CommandResult(String(localized: "Browsing privately."))
        case .privateClose:
            guard closePrivate() else { throw CommandError.unavailable(PrivateBrowsing.notOpen) }
            return CommandResult(String(localized: "Private window closed. Its tabs and site data are gone."))
        default:
            throw CommandError.unavailable("\(invocation.id) isn't available here.")
        }
    }

    /// The active profile's own session, behind the private one. Agents read from it while the user is private.
    var profileSession: ProfileSession { session(for: profiles.activeID) }
}

extension BrowserModel {
    static let privateCommands = [
        CommandRunner([.privateOpen, .privateClose]) { model, invocation, _ in try model.runPrivateCommand(invocation) },
    ]
}
