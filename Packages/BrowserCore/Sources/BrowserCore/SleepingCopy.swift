import Foundation

// Sleeping tabs stay readable: when a tab goes to sleep, Koru keeps a static copy of its page (a
// PDF of the whole page, in the caches folder). Opening the tab again shows the copy at once, over
// the page reloading behind it, until a click, a key or `tabs.showLivePage`.
// See docs/features/sleep-tabs.md.

/// The static copy of a sleeping tab's page.
public struct SleepingCopy: Sendable, Equatable {
    /// The address the page had when it went to sleep.
    public var url: URL?
    /// How far down the page was scrolled: 0 at the top, 1 at the bottom.
    public var scrollFraction: Double
    /// The PDF.
    public var file: URL

    /// Copies bigger than this are dropped: reloading a page that long is quicker than reading its copy.
    public static let maxBytes = 25_000_000
    /// At most this many copies wait to be taken; tabs beyond it sleep without one, so a big batch
    /// (memory pressure, Sleep Other Tabs) doesn't keep many pages alive while they wait.
    public static let maxWaiting = 10

    public init(url: URL?, scrollFraction: Double, file: URL) {
        self.url = url
        self.scrollFraction = scrollFraction
        self.file = file
    }

    /// `<tab id>.pdf`
    public static func fileName(for tab: UUID) -> String { tab.uuidString + ".pdf" }

    /// The folder of one profile's copies: `SleepingTabs/<profile id>` in the caches folder. It goes
    /// with the profile when the profile is deleted (DATA2-1).
    public static func folder(inCaches caches: URL, profile: UUID) -> URL {
        caches.appendingPathComponent("SleepingTabs", isDirectory: true).appendingPathComponent(profile.uuidString, isDirectory: true)
    }

    /// `scrollY` out of the document's height, from 0 to 1. 0 when the height isn't known.
    public static func scrollFraction(scrollY: Double, documentHeight: Double) -> Double {
        guard documentHeight > 0, scrollY.isFinite, documentHeight.isFinite else { return 0 }
        return min(1, max(0, scrollY / documentHeight))
    }

    /// Reads the page's answer to "scrollY scrollHeight", as `staticCopy()` asks it.
    public static func scrollFraction(fromAnswer answer: String?) -> Double {
        let numbers = (answer ?? "").split(separator: " ").compactMap { Double($0) }
        guard numbers.count == 2 else { return 0 }
        return scrollFraction(scrollY: numbers[0], documentHeight: numbers[1])
    }

    /// Whether the live page still shows the copied address. A page that went elsewhere (a link, a
    /// redirect to a sign-in page) ends the copy. The fragment doesn't count; an address not known
    /// yet still matches.
    public func matches(_ live: URL?) -> Bool {
        guard let live, let url else { return true }
        return Self.withoutFragment(live) == Self.withoutFragment(url)
    }

    /// Where the copy opens, in the coordinates of a PDF page `height` points tall (origin at the
    /// bottom): the top of what was on screen when the tab went to sleep.
    public func top(inPageOfHeight height: Double) -> Double {
        max(0, height * (1 - scrollFraction))
    }

    private static func withoutFragment(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        components.fragment = nil
        return components.string ?? url.absoluteString
    }
}
