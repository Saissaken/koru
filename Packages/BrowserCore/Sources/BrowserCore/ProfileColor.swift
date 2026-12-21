import Foundation

/// The color a profile tints the sidebar glass with, so you can tell profiles apart at a glance.
/// Names match the system colors, so the sidebar follows light, dark and Increase Contrast.
public enum ProfileColor: String, CaseIterable, Codable, Sendable {
    case blue, purple, pink, red, orange, yellow, green, mint, teal, indigo, brown, gray

    /// Reads a color name, ignoring case. `none` or an empty name means no color: nil inside `.some`.
    /// An unknown name returns nil.
    public static func parse(_ text: String) -> ProfileColor?? {
        let key = text.trimmingCharacters(in: .whitespaces).lowercased()
        if key.isEmpty || key == "none" || key == "clear" { return .some(nil) }
        return ProfileColor(rawValue: key).map { .some($0) }
    }

    /// The color a new profile gets: the first one no other profile uses, or nil if all are taken.
    public static func suggested(avoiding used: [ProfileColor?]) -> ProfileColor? {
        let taken = Set(used.compactMap { $0 })
        return allCases.first { !taken.contains($0) }
    }
}
