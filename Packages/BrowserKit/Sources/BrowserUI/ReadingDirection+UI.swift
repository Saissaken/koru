import AppKit
import BrowserCore
import SwiftUI

extension ReadingDirection {
    init(_ direction: NSUserInterfaceLayoutDirection) {
        self = direction == .rightToLeft ? .rightToLeft : .leftToRight
    }

    init(_ direction: LayoutDirection) {
        self = direction == .rightToLeft ? .rightToLeft : .leftToRight
    }
}

extension NSView {
    /// The view's reading direction; AppKit takes it from the app's language unless it is set.
    var readingDirection: ReadingDirection { ReadingDirection(userInterfaceLayoutDirection) }
}

extension ScreenSide {
    /// "Left" or "Right", for a choice of side that reads right in every language.
    var name: LocalizedStringKey { self == .left ? "Left" : "Right" }
}
