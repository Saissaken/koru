import Foundation

/// The zoom each site was left at, so a site you zoomed opens at that size again, in every tab.
/// One per profile, in Profiles/<id>/Zoom.json. Sites at 100% aren't stored.
public struct SiteZoomStore: Codable, Equatable, Sendable {
    /// Smallest and largest zoom, as a fraction: 0.5 is 50%.
    public static let range: ClosedRange<Double> = 0.5...3
    /// What Zoom In and Zoom Out add or take away.
    public static let step = 0.1
    /// The levels ⌘T offers for `site.zoom`, in percent.
    public static let choices = [50, 75, 90, 100, 110, 125, 150, 175, 200]

    /// Site (as `SitePermissionStore.site(of:)` names it) → zoom, as a fraction.
    public private(set) var sites: [String: Double] = [:]

    public init() {}

    /// The zoom a site opens at: 1 unless it was changed.
    public func zoom(for site: String?) -> Double {
        guard let site else { return 1 }
        return sites[site] ?? 1
    }

    /// Remembers a site's zoom. 100% forgets it.
    public mutating func set(_ zoom: Double, for site: String) {
        let level = Self.clamped(zoom)
        sites[site] = level == 1 ? nil : level
    }

    public mutating func reset(_ site: String) { sites[site] = nil }

    public mutating func removeAll() { sites = [:] }

    /// One Zoom In (`direction` 1) or Zoom Out (-1) from `zoom`, inside `range`.
    public static func stepped(_ zoom: Double, by direction: Int) -> Double {
        clamped(zoom + Double(direction) * step)
    }

    /// Inside `range`, rounded to whole percent so repeated steps don't drift (0.1 + 0.2 ≠ 0.3).
    public static func clamped(_ zoom: Double) -> Double {
        guard zoom.isFinite else { return 1 }
        let rounded = (zoom * 100).rounded() / 100
        return min(max(rounded, range.lowerBound), range.upperBound)
    }

    /// A zoom as people read it: 1.25 is 125.
    public static func percent(_ zoom: Double) -> Int { Int((zoom * 100).rounded()) }
}
