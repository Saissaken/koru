import Foundation

/// Links that another app hands over open in one profile: Slack in Work, Messages in Personal,
/// like Arc's Air Traffic Control. The Mac side learns which app sent a link from the Apple
/// event; the rules and how they combine with site rules live here.
public struct AppProfileRule: Codable, Hashable, Sendable, Identifiable {
    /// The app's bundle identifier, lowercased, like "com.tinyspeck.slackmacgap".
    public var bundleID: String
    /// The app's name as the person knows it, like "Slack".
    public var name: String
    public var profileID: Profile.ID

    public var id: String { bundleID }

    public init(bundleID: String, name: String, profileID: Profile.ID) {
        self.bundleID = bundleID
        self.name = name
        self.profileID = profileID
    }
}

extension SiteProfileRules {
    /// The stored form of a bundle id; nil if `text` can't be one (no dot, or spaces).
    public static func normalizeBundleID(_ text: String) -> String? {
        let id = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard id.contains("."), !id.hasPrefix("."), !id.hasSuffix("."), !id.contains(where: \.isWhitespace) else { return nil }
        return id
    }

    /// The rule for an app, found by bundle id or by name, ignoring case.
    public func appRule(for app: String) -> AppProfileRule? {
        let key = app.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return apps.first { $0.bundleID == key } ?? apps.first { $0.name.lowercased() == key }
    }

    /// Adds or replaces an app's rule. Returns the stored rule, nil if `bundleID` isn't one.
    @discardableResult
    public mutating func setApp(_ bundleID: String, name: String, to profileID: Profile.ID) -> AppProfileRule? {
        guard let id = Self.normalizeBundleID(bundleID) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = AppProfileRule(bundleID: id, name: trimmed.isEmpty ? id : trimmed, profileID: profileID)
        apps.removeAll { $0.bundleID == id }
        apps.append(rule)
        apps.sort { ($0.name.lowercased(), $0.bundleID) < ($1.name.lowercased(), $1.bundleID) }
        return rule
    }

    /// Removes an app's rule, found by bundle id or name. Returns it, nil if there was none.
    @discardableResult
    public mutating func removeApp(_ app: String) -> AppProfileRule? {
        guard let rule = appRule(for: app) else { return nil }
        apps.removeAll { $0.bundleID == rule.bundleID }
        return rule
    }
}
