import Foundation

/// Koru throws confetti the first time it opens after an update is installed. Not on a first
/// install, not on a relaunch of the same build, not when going back to an older one.
public enum UpdateCelebration {
    /// `lastLaunched` is the version Koru last opened as, nil the very first time.
    public static func shouldCelebrate(lastLaunched: String?, current: String) -> Bool {
        guard let lastLaunched, lastLaunched != current else { return false }
        // Build numbers compare as numbers; anything else (a local build) just has to differ.
        if let old = Int(lastLaunched), let new = Int(current) { return new > old }
        return true
    }
}
