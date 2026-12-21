import SwiftUI

/// Koru's brand colours, from docs/BRAND.md. Inside the app system colours come first: these are
/// for the icon and for moments like the welcome tour.
enum BrandColor {
    /// Fronda, `#0F5E45`: the main brand colour, the mark on light.
    static let fronda = Color(red: 0.059, green: 0.369, blue: 0.271)
    /// Savia, `#34C38F`: actions and focus.
    static let savia = Color(red: 0.204, green: 0.765, blue: 0.561)
    /// Brote, `#9BF0C2`: the accent on dark.
    static let brote = Color(red: 0.608, green: 0.941, blue: 0.761)
    /// The top of the app icon's background, `#2FD08F`.
    static let iconTop = Color(red: 0.184, green: 0.816, blue: 0.561)
    /// The bottom of the app icon's background, `#0A7350`.
    static let iconBottom = Color(red: 0.039, green: 0.451, blue: 0.314)

    /// The tint for buttons, switches and selection: dark enough for white text on top in both
    /// appearances, and bright enough to see on a dark window.
    static func action(for scheme: ColorScheme) -> Color {
        scheme == .dark ? iconBottom : fronda
    }
}
