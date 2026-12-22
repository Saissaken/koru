import BrowserCore
import Foundation
import WebEngine

/// Muting a tab, and zoom that each site remembers.
///
/// A muted tab keeps playing; you just don't hear it, and the page can't tell. Zoom In, Zoom Out
/// and Actual Size change the whole site, in every tab and next time (`SiteZoomStore`).
extension BrowserModel {
    func runSoundAndZoom(_ invocation: CommandInvocation) throws -> CommandResult {
        switch invocation.id {
        case .tabsMute:
            let id = try invocation.string("id").map(tabID) ?? requireSelected()
            let mute = invocation.boolean("muted") ?? !session.isMuted(id)
            guard session.setMuted(mute, tab: id) else { throw CommandError.unavailable("This version of macOS can't mute tabs.") }
            return CommandResult(mute ? String(localized: "Tab muted.") : String(localized: "Tab unmuted."))
        case .pageZoomIn, .pageZoomOut, .pageActualSize:
            let id = try requireSelected()
            let current = session.page(for: id).zoom
            let next = switch invocation.id {
            case .pageZoomIn: SiteZoomStore.stepped(current, by: 1)
            case .pageZoomOut: SiteZoomStore.stepped(current, by: -1)
            default: 1.0
            }
            session.setZoom(next, in: id)
            return CommandResult(String(localized: "Zoom \(Self.percentText(next))."))
        case .siteZoom:
            let level = invocation.integer("level") ?? 0
            let range = SiteZoomStore.range
            guard (SiteZoomStore.percent(range.lowerBound)...SiteZoomStore.percent(range.upperBound)).contains(level) else {
                throw CommandError.invalidValue("level (50 to 300)", String(level))
            }
            let id = try requireSelected()
            session.setZoom(Double(level) / 100, in: id)
            let text = Self.percentText(Double(level) / 100)
            guard let site = SitePermissionStore.site(of: session.tabs.tab(id)?.url) else { return CommandResult(String(localized: "Zoom \(text).")) }
            return CommandResult(String(localized: "\(site) at \(text)."))
        default:
            throw CommandError.unavailable("\(invocation.id) isn't a sound or zoom command.")
        }
    }

    /// A zoom as people read it in their language: 1.25 is "125%".
    static func percentText(_ zoom: Double) -> String { zoom.formatted(.percent.precision(.fractionLength(0))) }

    /// ⌘T entries for `site.zoom`: "Zoom example.com to 125%"…
    var siteZoomChoices: [CommandChoice] {
        guard let site = currentPermissionSite else { return [] }
        let current = SiteZoomStore.percent(session.zooms.zoom(for: site))
        return SiteZoomStore.choices.filter { $0 != current }.map { level in
            CommandChoice(.integer(level), title: String(localized: "Zoom \(site) to \(Self.percentText(Double(level) / 100))"), keywords: [site, "\(level)"])
        }
    }
}

extension BrowserModel {
    static let soundAndZoomCommands = [
        CommandRunner([.pageZoomIn, .pageZoomOut, .pageActualSize, .siteZoom, .tabsMute]) { model, invocation, _ in try model.runSoundAndZoom(invocation) },
    ]
}
