import Foundation

/// Letters typed in order but not side by side: "nt" finds New Tab, "rct" Reopen Closed Tab,
/// "gthb" github.com. `FoldedText` asks for it only when no prefix or substring matched, and
/// scores it below all of those. Works on folded text (`CommandBarSearch.normalize`); only
/// letters and digits count, so spaces and dots in the query are skipped.
///
/// The first letter must start a word, and two letters only match the first letters of words,
/// so short text doesn't find a page full of scattered letters. Every pass reads the text once,
/// left to right or right to left, and most texts are ruled out by `FuzzyMasks` without reading.
enum Fuzzy {
    /// Text this short matches the first letters of words only.
    static let acronymLength = 2
    /// A letter that starts a word.
    static let wordStartBonus = 10
    /// A letter right after the previous one.
    static let consecutiveBonus = 8
    /// The first letter at the start of the text; one less for every four letters further in.
    static let earlyBonus = 8
    /// Each letter skipped between two matched ones costs one, up to this much a gap.
    static let maxGapPenalty = 8
    /// A match spread thinner than this, per letter, is noise.
    static let minQualityPerLetter = 3

    /// Highest a page's fuzzy score goes: below "the address contains the text" (40).
    static let pageCeiling = 39
    /// Highest a command's fuzzy score goes: below "the title contains the text" (50).
    static let commandCeiling = 49
    /// Every word's first letter, nothing else ("rct" for Reopen Closed Tab): a strong match, like
    /// typing the start of the title, but below it (105).
    static let commandAcronymScore = 100
    /// A keyword counts a little less than the title.
    static let keywordPenalty = 4

    struct Match: Equatable {
        /// Higher is better; compare only between matches of the same query.
        var quality: Int
        /// The text's words' first letters, all of them and nothing else.
        var isAcronym: Bool
    }

    /// The best alignment of `query` in `text` found by a few linear passes, or nil.
    static func match(_ query: FuzzyQuery, in text: String, masks: FuzzyMasks) -> Match? {
        let q = query.scalars
        guard q.count >= acronymLength, let first = q.first,
              (query.mask & ~masks.all) == 0, (masks.starts & bit(first)) != 0 else { return nil }
        let scalars = text.unicodeScalars
        let acronym = acronymMatch(q, in: scalars, words: masks.words)
        guard q.count > acronymLength else { return acronym }
        let window = windowQuality(q, in: scalars).flatMap { $0 >= minQualityPerLetter * q.count ? $0 : nil }
        guard let window else { return acronym }
        return Match(quality: max(window, acronym?.quality ?? window), isAcronym: acronym?.isAcronym ?? false)
    }

    /// Maps a quality into 1...ceiling, keeping its order.
    static func band(_ quality: Int, letters: Int, ceiling: Int) -> Int {
        let top = earlyBonus + wordStartBonus * letters
        return 1 + min(max(quality, 0), top) * (ceiling - 1) / top
    }

    /// Each letter to the first letter of a word, in order, as early as possible.
    private static func acronymMatch(_ q: [Unicode.Scalar], in text: String.UnicodeScalarView, words: Int) -> Match? {
        var k = 0
        var quality = 0
        var position = 0
        var gap = 0
        var previousIsWord = false
        for scalar in text {
            let isWord = isWordScalar(scalar)
            if isWord, !previousIsWord, scalar == q[k] {
                quality += wordStartBonus + (k == 0 ? early(position) : -min(gap, maxGapPenalty))
                k += 1
                gap = 0
                if k == q.count { break }
            } else if isWord {
                gap += 1
            }
            previousIsWord = isWord
            position += 1
        }
        guard k == q.count else { return nil }
        return Match(quality: quality, isAcronym: q.count == words)
    }

    /// The shortest stretch of text that holds the letters in order, starting at a word, scored
    /// letter by letter.
    private static func windowQuality(_ q: [Unicode.Scalar], in text: String.UnicodeScalarView) -> Int? {
        // Left to right: the first letter where a word starts, then each next letter as early as possible.
        var end = text.startIndex
        var endOffset = 0
        var k = 0
        var previousIsWord = false
        while end < text.endIndex, k < q.count {
            let scalar = text[end]
            let isWord = isWordScalar(scalar)
            let matches = k == 0 ? isWord && !previousIsWord && scalar == q[0] : scalar == q[k]
            if matches { k += 1 }
            previousIsWord = isWord
            text.formIndex(after: &end)
            endOffset += 1
        }
        guard k == q.count else { return nil }

        // Right to left from just past the last letter: the latest start that still holds them all.
        var start = end
        var startOffset = endOffset
        var j = q.count - 1
        while j >= 0, start > text.startIndex {
            text.formIndex(before: &start)
            startOffset -= 1
            if text[start] == q[j], j > 0 || startsWord(at: start, in: text) { j -= 1 }
        }
        guard j < 0 else { return nil }

        // Left to right again inside the stretch, adding up bonuses and gaps.
        var quality = early(startOffset)
        var cursor = start
        var gap = 0
        var previousMatched = false
        k = 0
        previousIsWord = false // `start` starts a word, so what comes before it isn't a letter.
        while cursor < end, k < q.count {
            let scalar = text[cursor]
            let isWord = isWordScalar(scalar)
            if scalar == q[k] {
                if isWord, !previousIsWord { quality += wordStartBonus }
                if k > 0 { quality += previousMatched ? consecutiveBonus : -min(gap, maxGapPenalty) }
                k += 1
                gap = 0
                previousMatched = true
            } else {
                if isWord { gap += 1 }
                previousMatched = false
            }
            previousIsWord = isWord
            text.formIndex(after: &cursor)
        }
        return quality
    }

    private static func early(_ position: Int) -> Int { max(0, earlyBonus - position / 4) }

    private static func startsWord(at index: String.UnicodeScalarView.Index, in text: String.UnicodeScalarView) -> Bool {
        guard isWordScalar(text[index]) else { return false }
        guard index > text.startIndex else { return true }
        return !isWordScalar(text[text.index(before: index)])
    }

    /// A letter or a digit, like `Character.isLetter || isNumber`, with a fast path for ASCII.
    static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if value < 0x80 {
            return (value >= 0x61 && value <= 0x7A) || (value >= 0x30 && value <= 0x39) || (value >= 0x41 && value <= 0x5A)
        }
        return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
    }

    /// One of 64 bits for a letter or digit: a to z and 0 to 9 have their own, other letters share
    /// the rest. Two letters sharing a bit only make a mask check pass that a full pass then fails.
    static func bit(_ scalar: Unicode.Scalar) -> UInt64 {
        let value = scalar.value
        switch value {
        case 0x61...0x7A: return UInt64(1) << (value - 0x61)
        case 0x41...0x5A: return UInt64(1) << (value - 0x41)
        case 0x30...0x39: return UInt64(1) << (value - 0x30 + 26)
        default: return UInt64(1) << (36 + value % 28)
        }
    }
}

/// Typed text ready for fuzzy matching: built once per keystroke.
struct FuzzyQuery: Sendable {
    /// The text's letters and digits.
    let scalars: [Unicode.Scalar]
    /// Their bits (`Fuzzy.bit`).
    let mask: UInt64

    /// - Parameter folded: text already folded with `CommandBarSearch.normalize`.
    init(_ folded: String) {
        var scalars: [Unicode.Scalar] = []
        var mask: UInt64 = 0
        for scalar in folded.unicodeScalars where Fuzzy.isWordScalar(scalar) {
            scalars.append(scalar)
            mask |= Fuzzy.bit(scalar)
        }
        self.scalars = scalars
        self.mask = mask
    }
}

/// What fuzzy matching knows about a text without reading it again: which letters it has, which
/// start its words, and how many words. Built with the folded text, once per open of the bar.
struct FuzzyMasks: Sendable {
    let all: UInt64
    let starts: UInt64
    let words: Int

    /// - Parameter folded: text already folded with `CommandBarSearch.normalize`.
    init(_ folded: String) {
        var all: UInt64 = 0
        var starts: UInt64 = 0
        var words = 0
        var previousIsWord = false
        for scalar in folded.unicodeScalars {
            let isWord = Fuzzy.isWordScalar(scalar)
            if isWord {
                let bit = Fuzzy.bit(scalar)
                all |= bit
                if !previousIsWord {
                    starts |= bit
                    words += 1
                }
            }
            previousIsWord = isWord
        }
        self.all = all
        self.starts = starts
        self.words = words
    }
}
