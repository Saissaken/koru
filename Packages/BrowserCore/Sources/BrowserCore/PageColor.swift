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

    /// How light the color looks, 0 (black) to 1 (white): WCAG's relative luminance.
    public var luminance: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The color the sidebar takes: the page's, when the setting is on, the window isn't private
    /// and the page names a color you can see. Nil keeps the profile's color. A near-black page
    /// color in light mode, or a near-white one in dark mode, would dim the sidebar's text, so it
    /// is left out too.
    public static func sidebar(page: PageColor?, enabled: Bool, isPrivate: Bool, isDark: Bool) -> PageColor? {
        guard enabled, !isPrivate, let page, page.alpha >= 0.5 else { return nil }
        if isDark ? page.luminance > 0.8 : page.luminance < 0.05 { return nil }
        return page
    }
}
