import Foundation

/// Passkeys and security keys (WebAuthn) can't work in Koru until Apple grants its browser
/// entitlement, which needs a paid Developer ID. A site that tries one gets an error the person
/// can't make sense of, so Koru says why, once in a while per site, not on every retry.
public struct PasskeyNotice: Sendable {
    /// How long a site stays quiet after its notice.
    public static let quietPeriod: TimeInterval = 10 * 60

    private var lastShown: [String: Date] = [:]

    public init() {}

    /// Whether `site` may get a notice now.
    public func mayShow(for site: String, now: Date = Date()) -> Bool {
        guard let last = lastShown[site] else { return true }
        return now.timeIntervalSince(last) >= Self.quietPeriod
    }

    /// The notice was shown: `site` stays quiet for a while.
    public mutating func shown(for site: String, now: Date = Date()) {
        lastShown[site] = now
    }
}
