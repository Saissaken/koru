import BrowserCore
import Foundation
import os

/// Logs every problem saving or reading the app's files (`SaveProblems`) in the "Persistence"
/// category, so a file that couldn't be written or was set aside shows in Console.
enum SaveProblemLog {
    static func start() {
        let logger = Logger(subsystem: "com.saissaken.koru", category: "Persistence")
        SaveProblems.shared.setHandler { kind, url, error in
            let file = url.lastPathComponent
            let reason = error.map { String(describing: $0) } ?? ""
            switch kind {
            case .keptCopy:
                logger.notice("\(file, privacy: .public): saved by a newer Koru, copied aside before saving over it")
            case .setAside:
                logger.error("\(file, privacy: .public): unreadable, set aside: \(reason)")
            default:
                logger.error("\(file, privacy: .public): \(kind.rawValue, privacy: .public) failed: \(reason)")
            }
        }
    }
}
