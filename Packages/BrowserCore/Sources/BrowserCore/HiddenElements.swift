import Foundation

// Hide an element: banners, popups and boxes a person picked stay hidden on their site.
// Pure, so the list, the selector rules and the picker's answer are checked on Linux. The
// HideElements feature puts the list in pages and runs the picker.

/// The elements hidden on each site, as CSS selectors, in the order they were hidden.
/// Sites are named like `SitePermissionStore.site(of:)`: the host, with its port when it isn't the default.
public struct HiddenElements: Codable, Equatable, Sendable {
    /// More than this on one site and the oldest is dropped, so a list can't grow without end.
    public static let maxPerSite = 100
    /// A longer selector isn't one a person picked.
    public static let maxSelectorLength = 500

    public private(set) var sites: [String: [String]] = [:]

    public init() {}

    public func selectors(for site: String?) -> [String] {
        site.flatMap { sites[$0] } ?? []
    }

    /// Hides `selector` on `site`. False when it was already hidden there.
    @discardableResult
    public mutating func hide(_ selector: String, on site: String) throws -> Bool {
        let selector = try Self.validated(selector)
        var list = sites[site] ?? []
        guard !list.contains(selector) else { return false }
        list.append(selector)
        if list.count > Self.maxPerSite { list.removeFirst(list.count - Self.maxPerSite) }
        sites[site] = list
        return true
    }

    /// Shows everything hidden on `site` again. Returns how many selectors it forgot.
    @discardableResult
    public mutating func unhideAll(on site: String) -> Int {
        sites.removeValue(forKey: site)?.count ?? 0
    }

    /// A selector trimmed, or an error when it can't be one rule of a style sheet on its own: empty,
    /// too long, with a brace, `<`, a backslash, a comment or a control character, or with a
    /// bracket, parenthesis or quote left open, which would swallow the rules after it.
    public static func validated(_ raw: String) throws -> String {
        let selector = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selector.isEmpty else { throw CommandError.missingArgument("selector") }
        guard selector.count <= maxSelectorLength, !selector.contains("/*"), !selector.contains("*/"),
              !selector.unicodeScalars.contains(where: { "{}<\\".unicodeScalars.contains($0) || CharacterSet.controlCharacters.contains($0) }),
              isBalanced(selector)
        else { throw CommandError.invalidValue("selector", String(selector.prefix(80))) }
        return selector
    }

    /// Every `[` and `(` closed in order, and every quote closed, outside quotes.
    private static func isBalanced(_ selector: String) -> Bool {
        var open: [Character] = []
        var quote: Character?
        for character in selector {
            if let current = quote {
                if character == current { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "[", "(": open.append(character)
            case "]": if open.popLast() != "[" { return false }
            case ")": if open.popLast() != "(" { return false }
            default: break
            }
        }
        return open.isEmpty && quote == nil
    }

    /// `var koruHiddenElements = {"a.org":["#ad"]};`, for the feature script that runs before its engine.
    public var scriptVariable: String {
        "var koruHiddenElements = \(Self.json(sites));\n"
    }

    /// The selectors of one site as a JSON object, for the script that updates open pages.
    public func update(for site: String) -> String {
        Self.json([site: selectors(for: site)])
    }

    private static func json(_ value: [String: [String]]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}

/// What the page script answered: to the picker, or to a check of a typed selector.
public enum HiddenElementAnswer: Equatable, Sendable {
    /// The person picked an element; this selector matches it.
    case picked(selector: String)
    /// A typed selector is valid and matches this many elements.
    case matched(count: Int)
    /// Esc, or the page went away.
    case cancelled

    private struct Raw: Decodable {
        var ok: Bool
        var selector: String?
        var count: Int?
        var cancelled: Bool?
        var error: String?
    }

    public init(_ raw: String?) throws {
        guard let raw, let answer = try? JSONDecoder().decode(Raw.self, from: Data(raw.utf8)) else {
            throw CommandError.unavailable("The page didn't answer. Reload it and try again.")
        }
        if answer.cancelled == true {
            self = .cancelled
        } else if answer.ok, let selector = answer.selector {
            self = .picked(selector: try HiddenElements.validated(selector))
        } else if answer.ok, let count = answer.count {
            self = .matched(count: count)
        } else {
            throw CommandError.unavailable(answer.error ?? "The page refused.")
        }
    }
}
