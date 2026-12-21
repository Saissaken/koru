import BrowserCore
import Foundation

/// A feature's own list of sites, with their subdomains, like the sites where it stays out of the
/// way. Kept as `Sites.json` in the feature's folder.
@MainActor
public struct FeatureSites {
    public private(set) var list = AdBlockSites()
    private let url: URL

    /// Reads the list the feature saved before, if any.
    public init(in directory: URL) {
        url = directory.appendingPathComponent("Sites.json")
        if let data = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(AdBlockSites.self, from: data) {
            list = stored
        }
    }

    public func contains(_ site: String) -> Bool { list.isAllowed(site) }

    /// Adds or removes a site and saves the list.
    public mutating func set(_ site: String, _ isListed: Bool) {
        list.setAllowed(site, isListed)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? encoder.encode(list).write(to: url, options: .atomic)
    }

    /// The site a command names in its `site` argument, else the site of the page on screen.
    public static func site(of invocation: CommandInvocation, host: (any FeatureHost)?) throws -> String {
        if let typed = invocation.string("site") {
            guard let normalized = AdBlockSites.normalize(typed) else { throw CommandError.invalidValue("site", typed) }
            return normalized
        }
        guard let url = host?.currentURL, let current = AdBlockSites.site(for: url) else {
            throw CommandError.unavailable("No website is open.")
        }
        return current
    }

    /// After the list changed: installs the feature's scripts again and reloads the page on screen
    /// when it's on `site`, so the change shows at once.
    public static func apply(to site: String, host: (any FeatureHost)?) {
        host?.reinstallFeatures()
        if let url = host?.currentURL, let current = AdBlockSites.site(for: url), current == site || current.hasSuffix("." + site) {
            host?.reloadCurrentPage()
        }
    }
}
