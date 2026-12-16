import Foundation

// Small touches that make downloads feel like the Mac's own: progress on the Dock icon and
// "Where from" in Finder's Get Info, as Safari does.

extension DownloadList {
    /// How far the running downloads are together, from 0 to 1, for the Dock icon. Nil when
    /// nothing is downloading. Downloads of unknown size count as not started.
    public var combinedProgress: Double? {
        let running = active
        guard !running.isEmpty else { return nil }
        let sized = running.filter { ($0.totalBytes ?? 0) > 0 }
        let total = sized.reduce(Int64(0)) { $0 + ($1.totalBytes ?? 0) }
        guard total > 0 else { return 0 }
        let received = sized.reduce(Int64(0)) { $0 + min($1.receivedBytes, $1.totalBytes ?? 0) }
        return min(1, max(0, Double(received) / Double(total)))
    }
}

extension Download {
    /// The address Finder shows under "Where from": web addresses only, never a user name or
    /// password that was part of the link.
    public var whereFrom: String? {
        guard let sourceURL, let scheme = sourceURL.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var parts = URLComponents(url: sourceURL, resolvingAgainstBaseURL: false) else { return nil }
        parts.user = nil
        parts.password = nil
        return parts.url?.absoluteString
    }
}
