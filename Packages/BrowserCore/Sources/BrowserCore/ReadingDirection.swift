import Foundation

/// Which way the app's language reads. In Arabic or Hebrew the window is mirrored: the start of
/// a line, and the sidebar at the start, are on the right.
public enum ReadingDirection: String, Sendable, CaseIterable {
    case leftToRight, rightToLeft

    /// A point `x` points from the start of a line `width` wide, on screen (from its left side),
    /// or back again: mirroring is its own inverse.
    public func screenX(_ x: Double, width: Double) -> Double {
        self == .leftToRight ? x : width - x
    }

    /// Where a span `length` wide that starts `start` points from the start of the line begins on
    /// screen, measured from the left.
    public func screenStart(_ start: Double, length: Double, width: Double) -> Double {
        self == .leftToRight ? start : width - start - length
    }
}

/// A side of the window as it is on screen, whatever the language.
public enum ScreenSide: String, Sendable, CaseIterable {
    case left, right
}

extension SidebarPosition {
    /// The side of the window the sidebar is on: `leading` is the start of a line, so the left in
    /// English and the right in Arabic or Hebrew, like Finder's and Mail's sidebars.
    public func side(in direction: ReadingDirection) -> ScreenSide {
        switch (self, direction) {
        case (.leading, .leftToRight), (.trailing, .rightToLeft): .left
        case (.trailing, .leftToRight), (.leading, .rightToLeft): .right
        }
    }
}

extension CommandInvocation {
    /// The command an arrow-key shortcut runs, for a window that reads in `direction`. A split
    /// view's dividers are counted in reading order, so in a right-to-left language ⌃⌥⌘← must move
    /// one toward the end of the line to move it left on screen.
    public func forArrowKeys(in direction: ReadingDirection) -> CommandInvocation {
        guard direction == .rightToLeft, id == .splitResize, let by = integer("by") else { return self }
        var flipped = self
        flipped.arguments["by"] = .integer(-by)
        return flipped
    }
}
