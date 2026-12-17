import AppKit
import BrowserCore

/// The app that handed Koru a link, learned from the Apple event that carried it.
struct LinkSource: Equatable {
    var bundleID: String
    var name: String

    /// The last app that sent a link: ⌘T "Always Open Links from App in Profile" uses it when no
    /// app is named. Kept in memory only.
    @MainActor static var last: LinkSource?

    /// The app behind the Apple event being handled, if it's another app with a window. When
    /// macOS relays the link (a background agent sends it, as on some launches), there is none.
    @MainActor static func ofCurrentEvent() -> LinkSource? {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value, pid > 0,
              let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
              let bundleID = app.bundleIdentifier,
              bundleID != Bundle.main.bundleIdentifier else { return nil }
        return LinkSource(bundleID: bundleID, name: app.localizedName ?? bundleID)
    }

    /// An app named by the person: a bundle id, or the name of a running or installed app.
    @MainActor static func find(_ text: String) -> LinkSource? {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key) {
            return LinkSource(appAt: url) ?? LinkSource(bundleID: key, name: key)
        }
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName?.caseInsensitiveCompare(key) == .orderedSame }),
           let bundleID = app.bundleIdentifier {
            return LinkSource(bundleID: bundleID, name: app.localizedName ?? key)
        }
        let name = key.hasSuffix(".app") ? key : key + ".app"
        for folder in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] {
            if let source = LinkSource(appAt: URL(fileURLWithPath: folder).appendingPathComponent(name)) { return source }
        }
        return nil
    }

    /// The app bundle at `url`, with the name Finder shows.
    init?(appAt url: URL) {
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: url.path)
        self.init(bundleID: bundleID, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
    }

    init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}
