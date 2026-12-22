import Foundation

/// The icons a page declares in its HTML, for a site whose `/favicon.ico` is missing: tabs that
/// haven't loaded yet, like a big import, have no live page to ask.
public enum SiteIconLinks {
    /// How much of a page is read: icons are declared in its head.
    public static let maxPageBytes = 512 * 1024
    /// How many addresses are worth trying for one site.
    public static let maxCandidates = 4

    /// The icons to try, best first: the largest declared up to 512 pixels, one meant for dark
    /// pages last, then `/apple-touch-icon.png`, which many sites have without declaring it.
    public static func candidates(in html: String, page: URL) -> [URL] {
        var base = page
        var found: [(url: URL, size: Int, order: Int)] = []
        for tag in tags(in: html) {
            if tag.name == "base" {
                if let href = tag.attributes["href"], let url = URL(string: href, relativeTo: page)?.absoluteURL { base = url }
                continue
            }
            let kinds = (tag.attributes["rel"] ?? "").lowercased().split(whereSeparator: \.isWhitespace)
            let isApple = kinds.contains("apple-touch-icon") || kinds.contains("apple-touch-icon-precomposed")
            guard isApple || kinds.contains("icon"), let href = tag.attributes["href"], !href.isEmpty,
                  let url = URL(string: href, relativeTo: base)?.absoluteURL else { continue }
            var size = Int((tag.attributes["sizes"] ?? "").lowercased().prefix { $0.isNumber }) ?? (isApple ? 180 : 32)
            guard size <= 512 else { continue }
            if tag.attributes["media"]?.lowercased().contains("dark") == true { size = 0 }
            found.append((url, size, found.count))
        }
        var result = found.sorted { ($1.size, $0.order) < ($0.size, $1.order) }.map(\.url)
        if let touch = URL(string: "/apple-touch-icon.png", relativeTo: page)?.absoluteURL {
            result = Array(result.prefix(maxCandidates - 1)) + [touch]
        }
        var seen = Set<URL>()
        return result.filter { ($0.scheme == "https" || $0.scheme == "http") && seen.insert($0).inserted }
    }

    private struct Tag {
        var name: String
        var attributes: [String: String]
    }

    /// The `<link>` and `<base>` tags up to the page's body, comments skipped.
    private static func tags(in html: String) -> [Tag] {
        let text = Array(html.utf8)
        var tags: [Tag] = []
        var i = 0
        while let open = text[i...].firstIndex(of: UInt8(ascii: "<")) {
            i = open + 1
            if starts(text, at: i, with: "!--") {
                i = end(of: "-->", in: text, from: i + 3)
            } else if let raw = ["script", "style"].first(where: { isTag($0, in: text, at: i) }) {
                i = end(of: "</" + raw, in: text, from: i)
            } else if isTag("body", in: text, at: i) || starts(text, at: i, with: "/head") {
                break
            } else if let name = ["link", "base"].first(where: { isTag($0, in: text, at: i) }) {
                i += name.utf8.count
                tags.append(Tag(name: name, attributes: attributes(in: text, at: &i)))
            }
        }
        return tags
    }

    /// Reads `name="value"` pairs up to the tag's `>`.
    private static func attributes(in text: [UInt8], at i: inout Int) -> [String: String] {
        let (quote, apostrophe) = (UInt8(ascii: "\""), UInt8(ascii: "'"))
        let (close, equals, slash) = (UInt8(ascii: ">"), UInt8(ascii: "="), UInt8(ascii: "/"))
        var result: [String: String] = [:]
        while i < text.count, text[i] != close {
            if isSpace(text[i]) || text[i] == slash || text[i] == equals {
                i += 1
                continue
            }
            let nameStart = i
            while i < text.count, !isSpace(text[i]), text[i] != equals, text[i] != close, text[i] != slash { i += 1 }
            let name = String(decoding: text[nameStart..<i], as: UTF8.self).lowercased()
            while i < text.count, isSpace(text[i]) { i += 1 }
            guard i < text.count, text[i] == equals else {
                result[name] = result[name] ?? ""
                continue
            }
            i += 1
            while i < text.count, isSpace(text[i]) { i += 1 }
            guard i < text.count else { break }
            let start: Int
            let valueEnd: Int
            if text[i] == quote || text[i] == apostrophe {
                start = i + 1
                valueEnd = text[start...].firstIndex(of: text[i]) ?? text.count
                i = min(valueEnd + 1, text.count)
            } else {
                start = i
                while i < text.count, !isSpace(text[i]), text[i] != close { i += 1 }
                valueEnd = i
            }
            let value = String(decoding: text[start..<valueEnd], as: UTF8.self)
            result[name] = result[name] ?? value.replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }

    /// Whether `word` (lowercase) is at `i`, ignoring case.
    private static func starts(_ text: [UInt8], at i: Int, with word: String) -> Bool {
        let word = word.utf8
        guard i + word.count <= text.count else { return false }
        return zip(text[i...], word).allSatisfy { byte, expected in
            ((65...90).contains(byte) ? byte + 32 : byte) == expected
        }
    }

    private static func isTag(_ name: String, in text: [UInt8], at i: Int) -> Bool {
        let next = i + name.utf8.count
        guard next < text.count, starts(text, at: i, with: name) else { return false }
        return isSpace(text[next]) || text[next] == UInt8(ascii: ">") || text[next] == UInt8(ascii: "/")
    }

    /// Right after the next `word`, or the end of the text.
    private static func end(of word: String, in text: [UInt8], from start: Int) -> Int {
        var i = start
        while i < text.count {
            if starts(text, at: i, with: word) { return i + word.utf8.count }
            i += 1
        }
        return text.count
    }
}
