import Foundation

/// A page's own color: its `<meta name="theme-color">`, as WebKit reads it. With the setting on,
/// the sidebar takes it instead of the profile's color (`BrowserSettings.sidebarUsesPageColor`).
public struct PageColor: Equatable, Hashable, Sendable {
    /// sRGB components, 0 to 1.
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        func clamp(_ value: Double) -> Double { value.isFinite ? min(max(value, 0), 1) : 0 }
        self.red = clamp(red)
        self.green = clamp(green)
        self.blue = clamp(blue)
        self.alpha = clamp(alpha)
    }

    /// The color the sidebar takes: the page's, when the setting is on, the window isn't private
    /// and the page names a color you can see. Nil keeps the profile's color.
    public static func sidebar(page: PageColor?, enabled: Bool, isPrivate: Bool) -> PageColor? {
        guard enabled, !isPrivate, let page, page.alpha >= 0.5 else { return nil }
        return page
    }
}
