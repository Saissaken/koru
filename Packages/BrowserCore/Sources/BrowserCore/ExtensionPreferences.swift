import Foundation

// What Koru keeps about extensions besides the list of installed ones: the developer-mode
// switch, and the optional permissions you allowed, so you're not asked again after a restart.

/// Optional permissions and sites one extension was allowed in one profile.
public struct ExtensionGrants: Codable, Equatable, Sendable {
    /// API permissions, like "tabs".
    public var permissions: [String]
    /// Match patterns, like "https://*.example.com/*".
    public var sites: [String]

    public init(permissions: [String] = [], sites: [String] = []) {
        self.permissions = Array(Set(permissions)).sorted()
        self.sites = Array(Set(sites)).sorted()
    }

    public var isEmpty: Bool { permissions.isEmpty && sites.isEmpty }
}

/// Stored in the feature's folder as `Preferences.json`.
public struct ExtensionPreferences: Codable, Equatable, Sendable {
    /// Folders and zips may be installed. They carry no signature, so anything could be in them.
    public var developerMode = false
    /// What you allowed, by profile id, then by extension id.
    public private(set) var allowed: [String: [String: ExtensionGrants]] = [:]

    public init(developerMode: Bool = false) { self.developerMode = developerMode }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        developerMode = try container.decodeIfPresent(Bool.self, forKey: .developerMode) ?? false
        allowed = try container.decodeIfPresent([String: [String: ExtensionGrants]].self, forKey: .allowed) ?? [:]
    }

    private enum CodingKeys: String, CodingKey { case developerMode, allowed }

    public func grants(of extensionID: String, in profileID: UUID) -> ExtensionGrants {
        allowed[profileID.uuidString]?[extensionID] ?? ExtensionGrants()
    }

    /// Remembers what an extension is allowed now. Returns whether anything changed, to save only then.
    @discardableResult
    public mutating func remember(_ grants: ExtensionGrants, of extensionID: String, in profileID: UUID) -> Bool {
        let key = profileID.uuidString
        guard self.grants(of: extensionID, in: profileID) != grants else { return false }
        var profile = allowed[key] ?? [:]
        profile[extensionID] = grants.isEmpty ? nil : grants
        allowed[key] = profile.isEmpty ? nil : profile
        return true
    }

    /// Forgets what an extension was allowed, in every profile, when it's removed.
    public mutating func forget(_ extensionID: String) {
        for key in Array(allowed.keys) {
            allowed[key]?[extensionID] = nil
            if allowed[key]?.isEmpty == true { allowed[key] = nil }
        }
    }

    /// Refuses an unsigned package while developer mode is off. A .crx is signed; a folder (`data` nil) or a zip isn't.
    public func checkSigned(_ data: Data?) throws {
        guard !developerMode else { return }
        if let data, CRXPackage.isCRX(data) { return }
        throw ExtensionInstaller.Failure.needsDeveloperMode
    }
}
