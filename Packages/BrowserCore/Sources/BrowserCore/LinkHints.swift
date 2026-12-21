import Foundation

/// Click without the mouse, like Vimium: a shortcut puts letters on every link and button in
/// view; typing them clicks it. The page script shows the letters and listens to the keys; the
/// rules for the letters and for the script's answer live here, so they run in tests.
public enum LinkHints {
    /// Home-row letters first: the most hints get the easiest keys.
    public static let alphabet = Array("fjdkslaghrueiwoqptyvbcnmxz")

    /// `count` labels of equal length, none a prefix of another, so a hint clicks as soon as its
    /// last letter is typed. One letter while they fit, then two, and so on.
    public static func labels(count: Int, alphabet: [Character] = alphabet) -> [String] {
        guard count > 0, alphabet.count > 1 else { return [] }
        var length = 1
        var capacity = alphabet.count
        while capacity < count {
            length += 1
            capacity *= alphabet.count
        }
        return (0..<count).map { index in
            var value = index
            var letters: [Character] = []
            for _ in 0..<length {
                letters.append(alphabet[value % alphabet.count])
                value /= alphabet.count
            }
            return String(letters)
        }
    }

    /// The most hints a page shows: every two-letter label.
    public static var maxHints: Int { alphabet.count * alphabet.count }

    /// The label sets the page script picks from by how many hints it has: one letter while they
    /// fit, else two. As a JSON object `{"1": [...], "2": [...]}`.
    public static var labelSetsJSON: String {
        let sets = ["1": labels(count: alphabet.count), "2": labels(count: maxHints)]
        let data = (try? JSONEncoder().encode(sets)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// What the page script answered.
    public enum Answer: Equatable, Sendable {
        /// A hint was typed and its element clicked or focused.
        case clicked
        /// A hint on a link was typed to open it in a new tab.
        case open(URL)
        /// Esc, a click, scrolling or another page.
        case cancelled
        /// Nothing to click in view.
        case nothing

        private struct Raw: Decodable {
            var result: String
            var url: String?
        }

        public init(_ raw: String?) throws {
            guard let raw, let answer = try? JSONDecoder().decode(Raw.self, from: Data(raw.utf8)) else {
                throw CommandError.unavailable("The page didn't answer. Reload it and try again.")
            }
            switch answer.result {
            case "clicked": self = .clicked
            case "nothing": self = .nothing
            case "open":
                guard let text = answer.url, let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
                    self = .cancelled
                    return
                }
                self = .open(url)
            default: self = .cancelled
            }
        }
    }
}
