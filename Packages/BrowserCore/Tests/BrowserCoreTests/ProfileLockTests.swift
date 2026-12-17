import Foundation
import Testing
@testable import BrowserCore

@Suite struct ProfileLockTests {
    let work = UUID(), home = UUID()

    @Test func nothingLocksByDefault() {
        let settings = BrowserSettings()
        #expect(ProfileLock.lockableTargets(settings: settings).isEmpty)
        #expect(!ProfileLock.locksByItself(.privateWindow, settings: settings))
        #expect(settings.lockAfterMinutes == 5)
    }

    @Test func profilesAndPrivateWindowsLockWhenAsked() {
        var settings = BrowserSettings()
        #expect(ProfileLock.setLocks(work, true, in: &settings))
        #expect(!ProfileLock.setLocks(work, true, in: &settings))
        settings.locksPrivateWindows = true
        #expect(ProfileLock.lockableTargets(settings: settings) == [.profile(work), .privateWindow])
        #expect(ProfileLock.locksByItself(ProfileLock.target(activeProfile: work, isPrivate: false), settings: settings))
        #expect(!ProfileLock.locksByItself(.profile(home), settings: settings))
        #expect(ProfileLock.target(activeProfile: home, isPrivate: true) == .privateWindow)
        #expect(ProfileLock.setLocks(work, false, in: &settings))
        #expect(settings.lockedProfiles.isEmpty)
    }

    @Test func locksOnlyAfterLongEnoughAway() {
        var settings = BrowserSettings()
        settings.lockAfterMinutes = 15
        let now = Date(timeIntervalSince1970: 10_000)
        #expect(!ProfileLock.awayLongEnough(since: nil, now: now, settings: settings))
        #expect(!ProfileLock.awayLongEnough(since: now.addingTimeInterval(-14 * 60), now: now, settings: settings))
        #expect(ProfileLock.awayLongEnough(since: now.addingTimeInterval(-15 * 60), now: now, settings: settings))
        #expect(ProfileLock.validAfter(7) == 5 && ProfileLock.validAfter(60) == 60)
    }

    @Test func onlyUnlockingAndLeavingRunWhileLocked() {
        #expect(ProfileLock.allowedWhileLocked.contains(.profilesUnlock))
        #expect(ProfileLock.allowedWhileLocked.contains(.profilesSwitch))
        #expect(!ProfileLock.allowedWhileLocked.contains(.tabsEditAddress))
        #expect(!ProfileLock.allowedWhileLocked.contains(.historySearch))
    }

    @Test func lockSettingsAreSaved() throws {
        var settings = BrowserSettings()
        settings.lockedProfiles = [work]
        settings.locksPrivateWindows = true
        settings.lockAfterMinutes = 60
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.lockedProfiles == [work] && decoded.locksPrivateWindows && decoded.lockAfterMinutes == 60)
    }
}
