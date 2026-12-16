import Foundation

/// Which tab the media keys, Control Center and ⌘T "Play or Pause Media" control: the tab that
/// played sound last, not the tab in front. It stays in charge after you pause it, so Play picks
/// up where you left off, until another tab starts playing.
public struct MediaFocus: Equatable, Sendable {
    /// Tabs making sound now, the one that started last at the end.
    public private(set) var playing: [Tab.ID] = []
    /// The tab media controls act on. Nil until a tab plays.
    public private(set) var target: Tab.ID?

    public init() {}

    /// A tab started or stopped making sound.
    public mutating func update(_ tab: Tab.ID, isPlaying: Bool) {
        playing.removeAll { $0 == tab }
        if isPlaying {
            playing.append(tab)
            target = tab
        } else if target == tab, let other = playing.last {
            // Pausing one tab while another still plays: the controls follow the one you can hear.
            target = other
        }
    }

    /// A tab closed or went to sleep: it can't be controlled any more.
    public mutating func forget(_ tab: Tab.ID) {
        playing.removeAll { $0 == tab }
        if target == tab { target = playing.last }
    }

    /// Drops tabs that are no longer open.
    public mutating func keep(only open: Set<Tab.ID>) {
        for tab in playing + [target].compactMap({ $0 }) where !open.contains(tab) { forget(tab) }
    }

    public func isPlaying(_ tab: Tab.ID) -> Bool { playing.contains(tab) }
}
