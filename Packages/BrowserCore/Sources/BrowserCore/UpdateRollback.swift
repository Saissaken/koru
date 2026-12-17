import Foundation

/// `updates.rollback`: goes back to the version you had before the last update, when an update
/// goes wrong. Your data stays: profiles, tabs and settings live outside the app.
///
/// Sparkle never installs an older build, so Koru keeps a copy of itself right before each update
/// installs, and puts that copy back when you ask. After going back, updates skip the build you
/// left until a newer one is out. Pure, so the decisions are checked on Linux.
public enum UpdateRollback {
    /// The copy of Koru kept before the last update.
    public struct KeptVersion: Codable, Equatable, Sendable {
        /// `CFBundleVersion`, the build number updates compare.
        public var build: String
        /// `CFBundleShortVersionString`, as people see it.
        public var version: String
        public var keptAt: Date

        public init(build: String, version: String, keptAt: Date) {
            self.build = build
            self.version = version
            self.keptAt = keptAt
        }
    }

    /// Name of the folder that holds the copy, and of the file that describes it, in Koru's storage.
    public static let folderName = "Previous Version"
    public static let infoFileName = "Previous Version.json"

    /// The kept copy to go back to: only one older than the build that's running.
    public static func target(running: String, kept: KeptVersion?) -> KeptVersion? {
        guard let kept, isOlder(kept.build, than: running) else { return nil }
        return kept
    }

    /// Whether an update to `build` may be offered after going back from `left`: only builds
    /// newer than the one that went wrong.
    public static func offers(_ build: String, after left: String?) -> Bool {
        guard let left else { return true }
        return isOlder(left, than: build)
    }

    /// The build updates still skip. Forgotten once a build newer than it runs.
    public static func stillSkipped(_ left: String?, running: String) -> String? {
        guard let left, !isOlder(left, than: running) else { return nil }
        return left
    }

    /// The kept copy is taken once per build: when an update is ready and the copy isn't of the
    /// build that's running yet.
    public static func needsCopy(running: String, kept: KeptVersion?) -> Bool {
        kept?.build != running
    }

    /// The argument the version put back gets: the process id of the one going away, which it
    /// waits for before it opens your profiles, so the two never share them.
    public static let waitArgument = "--koru-replaces"

    /// The process id after `waitArgument`, if there is one.
    public static func replacedProcess(in arguments: [String]) -> Int32? {
        guard let index = arguments.firstIndex(of: waitArgument), index + 1 < arguments.count else { return nil }
        return Int32(arguments[index + 1]).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Compares builds part by part as numbers: `9` is older than `10`, `181` than `181.1`.
    public static func isOlder(_ build: String, than other: String) -> Bool {
        let lhs = parts(build)
        let rhs = parts(other)
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left < right }
        }
        return false
    }

    private static func parts(_ build: String) -> [Int] {
        build.split(separator: ".").map { Int($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
    }
}
