import Foundation

// The page assistant: Summarize, Translate and Ask About This Page, answered by Apple's
// on-device model. This file is the part that doesn't need the model: how a page is cut to fit
// its small context window, which passages answer a question, and what each prompt says.
// The feature (`Packages/BrowserKit/Sources/PageAssistant`) runs the plan with Foundation Models.

/// What the user asked about a page.
public enum AssistantTask: Hashable, Sendable {
    case summarize
    /// `language` is a BCP 47 code such as `es` or `pt-BR`.
    case translate(language: String)
    case ask(question: String)
}

/// The on-device model reads about 4,096 tokens at once: instructions, prompt and answer together.
/// These budgets leave room for the instructions and the answer.
public enum AssistantLimits {
    public static let contextTokens = 4_096
    /// Page text per summary step. The answer is short, so most of the window is page.
    public static let summaryChunkTokens = 2_300
    /// Notes from several parts that are combined in one step.
    public static let combineTokens = 2_300
    /// A translation is as long as its source, so each step takes less of the page.
    public static let translateChunkTokens = 1_200
    /// Passages that go with a question.
    public static let askTokens = 2_200
    /// Passages are this long when picking the ones that answer a question.
    public static let passageTokens = 220
    /// Longer pages are summarized from their first parts, and the card says so.
    public static let maxSummaryParts = 12
    public static let maxTranslateParts = 24
    /// Less page text than this is "nothing to read".
    public static let minimumCharacters = 40
}

/// A cautious token count for budgets, without the model's tokenizer (which only macOS has).
/// Latin text is about four characters a token; other scripts about one or two. It errs high so
/// a step never overflows the window.
public enum TokenEstimate {
    public static func tokens(in text: String) -> Int {
        var ascii = 0
        var other = 0
        for scalar in text.unicodeScalars {
            if scalar.isASCII { ascii += 1 } else { other += 1 }
        }
        // 3.2 characters a token for ASCII; accented Latin and other scripts count as one each.
        return Int((Double(ascii) / 3.2).rounded(.up)) + other
    }
}

/// Cuts page text into parts that fit a budget, at paragraph, then sentence, then word boundaries.
public enum PageChunker {
    /// Lines of page text, without blank lines, repeated whitespace or lines with only a symbol or two.
    public static func paragraphs(of text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { $0.count >= 3 }
    }

    /// Page text as parts of at most `maxTokens` each, in reading order.
    public static func chunks(of text: String, maxTokens: Int) -> [String] {
        var chunks: [String] = []
        var current: [String] = []
        var currentTokens = 0
        func flush() {
            if !current.isEmpty { chunks.append(current.joined(separator: "\n")) }
            current = []
            currentTokens = 0
        }
        for piece in paragraphs(of: text).flatMap({ fitting($0, maxTokens: maxTokens) }) {
            let tokens = TokenEstimate.tokens(in: piece) + 1
            if currentTokens + tokens > maxTokens { flush() }
            current.append(piece)
            currentTokens += tokens
        }
        flush()
        return chunks
    }

    /// One paragraph as pieces that each fit, split at sentences and, for a very long sentence, at words.
    static func fitting(_ paragraph: String, maxTokens: Int) -> [String] {
        guard TokenEstimate.tokens(in: paragraph) > maxTokens else { return [paragraph] }
        let sentences = splitSentences(paragraph)
        let units = sentences.count > 1 ? sentences : paragraph.split(separator: " ").map(String.init)
        var pieces: [String] = []
        var current = ""
        for unit in units {
            let candidate = current.isEmpty ? unit : current + " " + unit
            if TokenEstimate.tokens(in: candidate) > maxTokens, !current.isEmpty {
                pieces.append(current)
                current = unit
            } else {
                current = candidate
            }
        }
        if !current.isEmpty { pieces.append(current) }
        // A sentence that still doesn't fit is split again, by words.
        return pieces.flatMap { piece in
            TokenEstimate.tokens(in: piece) > maxTokens && sentences.count > 1 ? fitting(piece, maxTokens: maxTokens) : [piece]
        }
    }

    static func splitSentences(_ text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            current.append(character)
            let ends = ".!?。！？".contains(character)
            let next = index + 1 < characters.count ? characters[index + 1] : " "
            if ends, next == " " {
                sentences.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { sentences.append(rest) }
        return sentences
    }

    /// Notes from many parts, grouped so each group fits one combine step.
    public static func groups(of notes: [String], maxTokens: Int) -> [[String]] {
        var groups: [[String]] = []
        var current: [String] = []
        var tokens = 0
        for note in notes {
            let cost = TokenEstimate.tokens(in: note) + 4
            if tokens + cost > maxTokens, !current.isEmpty {
                groups.append(current)
                current = []
                tokens = 0
            }
            current.append(note)
            tokens += cost
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }
}

/// Picks the passages of a page that most likely answer a question: shared words, rarer words
/// counting more (a small BM25), then the best ones in reading order, within a budget.
public enum PassageRanker {
    public static func relevant(_ text: String, to question: String, maxTokens: Int = AssistantLimits.askTokens) -> [String] {
        let passages = PageChunker.chunks(of: text, maxTokens: AssistantLimits.passageTokens)
        let all = passages.joined(separator: "\n")
        // A page that fits whole goes whole: the model sees everything.
        if TokenEstimate.tokens(in: all) <= maxTokens { return passages }
        let terms = Set(words(question))
        guard !terms.isEmpty else { return firstFitting(passages, maxTokens: maxTokens) }

        let tokenized = passages.map(words)
        let averageLength = Double(tokenized.map(\.count).reduce(0, +)) / Double(max(tokenized.count, 1))
        var documentFrequency: [String: Int] = [:]
        for passage in tokenized {
            for term in Set(passage) where terms.contains(term) { documentFrequency[term, default: 0] += 1 }
        }
        let count = Double(passages.count)
        let scores: [Double] = tokenized.map { passage in
            var frequency: [String: Int] = [:]
            for word in passage where terms.contains(word) { frequency[word, default: 0] += 1 }
            return frequency.reduce(0) { sum, entry in
                let df = Double(documentFrequency[entry.key] ?? 0)
                let idf = log(1 + (count - df + 0.5) / (df + 0.5))
                let tf = Double(entry.value)
                let length = Double(passage.count) / max(averageLength, 1)
                return sum + idf * tf * 2.2 / (tf + 1.2 * (0.25 + 0.75 * length))
            }
        }
        guard scores.contains(where: { $0 > 0 }) else { return firstFitting(passages, maxTokens: maxTokens) }

        // The page's opening says what it is about, so it always comes along, then the best matches.
        var chosen: Set<Int> = [0]
        var used = TokenEstimate.tokens(in: passages[0])
        for index in passages.indices.sorted(by: { scores[$0] > scores[$1] }) where scores[index] > 0 && !chosen.contains(index) {
            let cost = TokenEstimate.tokens(in: passages[index]) + 1
            if used + cost > maxTokens { continue }
            chosen.insert(index)
            used += cost
        }
        return chosen.sorted().map { passages[$0] }
    }

    private static func firstFitting(_ passages: [String], maxTokens: Int) -> [String] {
        var used = 0
        return Array(passages.prefix { passage in
            used += TokenEstimate.tokens(in: passage) + 1
            return used <= maxTokens
        })
    }

    /// Lowercased words without accents, leaving out the most common words in a few languages.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 && !stopWords.contains($0) }
    }

    static let stopWords: Set<String> = [
        // English
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "for", "is", "are", "was", "were", "be", "it", "this",
        "that", "what", "which", "who", "how", "why", "when", "where", "does", "do", "did", "with", "as", "at", "by",
        "from", "about", "can", "i", "you", "me", "my", "page", "article", "say", "says", "tell",
        // Spanish and Portuguese
        "el", "la", "los", "las", "un", "una", "y", "o", "de", "del", "en", "que", "es", "son", "por", "para", "con",
        "como", "cual", "quien", "donde", "cuando", "se", "su", "lo", "al", "dice", "pagina", "articulo", "da", "do", // english-check: ignore
        "os", "as", "um", "uma", "no", "na", "e",
        // French, German, Italian
        "le", "les", "des", "du", "et", "est", "une", "der", "die", "das", "und", "ist", "ein", "eine", "il", "di", "che",
    ]
}

/// What the assistant tells the model. Instructions are in English, which the model follows best;
/// answers come in the language asked for.
public enum AssistantPrompts {
    /// The language the answer is written in, by name, for the instructions: "Spanish".
    public static func languageName(_ code: String) -> String {
        Locale(identifier: "en_US").localizedString(forIdentifier: code)
            ?? Locale(identifier: "en_US").localizedString(forLanguageCode: code)
            ?? code
    }

    public static func summaryInstructions(answerLanguage: String) -> String {
        """
        You summarize web pages for the person reading them. Be accurate and neutral, and use only \
        what the page says. Leave out menus, ads, cookie notices and links. Write in \(languageName(answerLanguage)).
        """
    }

    /// One part of a long page, as short notes that a later step combines.
    public static func notesPrompt(_ chunk: String, title: String, part: Int, of parts: Int) -> String {
        """
        This is part \(part) of \(parts) of the page "\(title)". Write the key facts of this part as up to \
        five short bullet points that start with "• ". No introduction.

        \(chunk)
        """
    }

    /// The whole page in one step, or the notes of every part.
    public static func summaryPrompt(_ text: String, title: String, fromNotes: Bool) -> String {
        let source = fromNotes ? "These are notes from every part of the page" : "This is the page"
        return """
        \(source) "\(title)". Write one sentence that says what the page is about, then the most \
        important points as three to six short bullet points that start with "• ". No title, no introduction.

        \(text)
        """
    }

    public static func translationInstructions(to language: String) -> String {
        """
        You translate web pages into \(languageName(language)). Translate everything you are given, \
        faithfully and naturally, keeping the paragraphs. Answer with the translation only, with no notes.
        """
    }

    public static func translationPrompt(_ chunk: String) -> String { chunk }

    public static func askInstructions(answerLanguage: String) -> String {
        """
        You answer questions about a web page for the person reading it, using only the excerpts \
        of the page you are given. If they don't contain the answer, say so in one sentence. Be brief: \
        a few sentences or a short list. Answer in the language of the question; if unsure, in \
        \(languageName(answerLanguage)).
        """
    }

    public static func askPrompt(_ question: String, title: String, passages: [String]) -> String {
        """
        Excerpts of the page "\(title)":

        \(passages.joined(separator: "\n…\n"))

        Question: \(question)
        """
    }

    /// A follow-up in the same conversation: the excerpts it needs, if they weren't sent yet.
    public static func followUpPrompt(_ question: String, newPassages: [String]) -> String {
        guard !newPassages.isEmpty else { return question }
        return """
        More excerpts of the page:

        \(newPassages.joined(separator: "\n…\n"))

        Question: \(question)
        """
    }
}

/// Model output as plain text for the card: the model likes Markdown, the card shows text.
public enum AssistantText {
    /// Drops `**` and `__`, turns `- ` and `* ` list items into `• ` and removes `#` from headings.
    /// Safe on text that's still being written: a lone `*` at the very end is held back, so the
    /// cleaned text only ever grows as more arrives.
    public static func clean(_ raw: String) -> String {
        var lines: [String] = []
        for line in raw.components(separatedBy: "\n") {
            var text = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            let trimmed = text.drop { $0 == " " }
            let indent = String(text.prefix(text.count - trimmed.count))
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                text = indent + "• " + trimmed.dropFirst(2)
            } else if trimmed.hasPrefix("#") {
                text = String(trimmed.drop { $0 == "#" }.drop { $0 == " " })
            }
            lines.append(text)
        }
        // A list item that has only its "-" so far waits for its space.
        if let last = lines.last, last.trimmingCharacters(in: .whitespaces) == "-" { lines[lines.count - 1] = "" }
        var result = lines.joined(separator: "\n")
        while result.hasSuffix("*") || result.hasSuffix("_") || result.hasSuffix("#") { result.removeLast() }
        return result
    }
}

/// ⌘T offers "Ask About This Page" when what's typed reads like a question.
public enum AssistantQuestion {
    static let questionWords: Set<String> = [
        "what", "why", "how", "who", "when", "where", "which", "does", "is", "are", "can", "should", "explain", "summarize",
        "que", "qué", "por", "como", "cómo", "quien", "quién", "cuando", "cuándo", "donde", "dónde", "cual", "cuál", "explica", "explicá", // english-check: ignore
        "resumi", "resumí", "resume", "pourquoi", "comment", "warum", "wie", "was",
    ]

    /// True for "what does it cost?", a Spanish question with its opening mark, or "how do I install it";
    /// never for an address or one word.
    public static func looksLikeQuestion(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 8, !text.contains("://"), text.contains(" ") else { return false }
        if text.hasSuffix("?") || text.hasPrefix("¿") { return true } // english-check: ignore
        let first = text.lowercased().split(separator: " ").first.map(String.init) ?? ""
        return questionWords.contains(first) && text.split(separator: " ").count >= 3
    }

    /// The ⌘T line that asks `text` about the page, when it reads like a question.
    public static func suggestion(for text: String, in catalog: CommandCatalog) -> CommandEntry? {
        guard looksLikeQuestion(text), let descriptor = catalog.descriptor(.aiAsk) else { return nil }
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return CommandEntry(
            invocation: CommandInvocation(.aiAsk, ["question": .string(question)]),
            descriptor: descriptor, choiceTitle: question, keywords: []
        )
    }
}

/// The page assistant's state, for `ai.status`.
public struct AssistantStatus: Codable, Equatable, Sendable {
    /// `available`, `deviceNotEligible`, `appleIntelligenceOff`, `modelNotReady` or `needsNewerMacOS`.
    public var availability: String
    public var isEnabled: Bool
    /// Why it can't run, when it can't.
    public var reason: String?
    /// What's running or shown now: `summarize`, `translate` or `ask`. Nil when nothing is.
    public var task: String?
    public var isRunning: Bool
    public var answer: String?

    public init(availability: String, isEnabled: Bool, reason: String?, task: String?, isRunning: Bool, answer: String?) {
        self.availability = availability
        self.isEnabled = isEnabled
        self.reason = reason
        self.task = task
        self.isRunning = isRunning
        self.answer = answer
    }
}
