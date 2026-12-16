import Foundation

/// A copied page link: the address as plain text, plus an HTML link with the page's title, so
/// Notes, Mail, Notion or Slack paste a titled link and Terminal pastes the bare address.
public struct LinkClipboard: Equatable, Sendable {
    public var plainText: String
    public var html: String
    public var title: String

    public init(url: URL, title: String) {
        plainText = url.absoluteString
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmed.isEmpty ? (url.host ?? url.absoluteString) : trimmed
        html = #"<a href="\#(Self.escape(plainText))">\#(Self.escape(self.title))</a>"#
    }

    static func escape(_ text: String) -> String {
        var out = ""
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(character)
            }
        }
        return out
    }
}
