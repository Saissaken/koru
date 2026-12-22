import Foundation

// Natural-language commands in ⌘T: "close all YouTube tabs", in English or other languages.
// Apple's on-device model turns the sentence into commands from the catalog. Everything it
// can't get wrong safely lives here, in pure Swift: when to offer it, which commands it may
// pick, the prompt, and turning its answer into checked invocations (CommandPlan.swift).

public enum CommandIntent {
    /// Where ⌘T puts the "Ask Koru" row.
    public enum Placement: Equatable, Sendable {
        /// The text starts like an order ("close…" and its Spanish forms): the row comes first.
        case top
        /// A sentence that may be a search too: the row comes after the first result.
        case afterFirst
    }

    /// Words that start an order, in English and Spanish, folded (no accents, lowercase).
    static let actionWords: Set<String> = [
        "close", "open", "switch", "go", "clear", "delete", "remove", "reload", "mute", "show", "hide",
        "move", "split", "zoom", "copy", "reopen", "turn", "add", "pin", "download", "find", "put", "make",
        "cerra", "cerrar", "cierra", "abri", "abrir", "abre", "cambia", "cambiar", "anda", "ir", "borra",  // english-check: ignore
        "borrar", "limpia", "limpiar", "elimina", "eliminar", "recarga", "recargar", "silencia", "mostra",  // english-check: ignore
        "mostrar", "muestra", "oculta", "ocultar", "mueve", "dividi", "dividir", "copia", "copiar",
        "reabri", "reabrir", "activa", "activar", "desactiva", "desactivar", "agrega", "agregar", "descarga",  // english-check: ignore
        "descargar", "busca", "pone", "poner", "hace",
    ]

    /// Whether ⌘T should offer to do what the text asks, and where. Nil for addresses, short
    /// text and the exact title of a command, which the normal results already cover.
    public static func placement(for raw: String, commandTitles: [String] = []) -> Placement? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = Self.words(text)
        guard words.count >= 3 else { return nil }
        if case .url? = AddressInput.resolve(text) { return nil }
        let folded = fold(text)
        if commandTitles.contains(where: { fold($0) == folded }) { return nil }
        return actionWords.contains(words[0]) ? .top : .afterFirst
    }

    /// The command bar's results with the "Ask Koru" row where it belongs, or unchanged.
    public static func insertingAsk(_ text: String, into suggestions: [CommandSuggestion], commandTitles: [String] = []) -> [CommandSuggestion] {
        guard let placement = placement(for: text, commandTitles: commandTitles) else { return suggestions }
        let ask = CommandSuggestion.ask(text.trimmingCharacters(in: .whitespacesAndNewlines))
        var result = suggestions
        result.insert(ask, at: placement == .top ? 0 : min(1, result.count))
        return result
    }

    // MARK: Which commands the model may choose

    /// Commands that act on tabs: the model names the tabs in words and Koru fills in their ids.
    public static let tabCommands: Set<CommandID> = [.tabsClose, .tabsSelect, .splitOpen, .splitAdd, .tabsRename]
    /// Always in the prompt: most requests are about tabs.
    static let alwaysOffered: [CommandID] = [.tabsClose, .tabsSelect, .tabsNew]
    /// Not shown in ⌘T but fine to run from a sentence.
    static let alsoAllowed: Set<CommandID> = [.tabsSelect, .tabsOpen]
    /// Never from a sentence: agent tools, files and the assistant itself.
    static let neverOffered: Set<CommandID> = [
        .profilesExport, .profilesImport, .pageRead, .pageFind, .pageClick, .pageType, .pageScroll,
        .pageScreenshot, .diagnosticsShare, .commandBarAsk, .settingsNaturalLanguage,
    ]

    /// Whether a sentence may run this command.
    public static func isOffered(_ descriptor: CommandDescriptor) -> Bool {
        guard descriptor.showsInCommandBar || alsoAllowed.contains(descriptor.id) else { return false }
        if neverOffered.contains(descriptor.id) || descriptor.id.rawValue.hasPrefix("agents.") { return false }
        return true
    }

    /// The few commands worth putting in the prompt for this text, best first. The model has a
    /// small context, so it sees about a dozen, and can pick only among them.
    public static func candidates(for text: String, in catalog: CommandCatalog, limit: Int = 14) -> [CommandDescriptor] {
        let terms = expandedTerms(text)
        let offered = catalog.descriptors.filter(isOffered)
        let scored = offered.indices.compactMap { index -> (Int, Int, CommandDescriptor)? in
            let score = relevance(of: offered[index], to: terms)
            return score > 0 ? (score, index, offered[index]) : nil
        }
        .sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
        .map(\.2)
        var result: [CommandDescriptor] = alwaysOffered.compactMap { id in offered.first { $0.id == id } }
        for descriptor in scored where result.count < limit && !result.contains(where: { $0.id == descriptor.id }) {
            result.append(descriptor)
        }
        return result
    }

    static func relevance(of descriptor: CommandDescriptor, to terms: Set<String>) -> Int {
        let title = Set(words(descriptor.title))
        let keywords = Set(descriptor.keywords.flatMap(words))
        let summary = Set(words(descriptor.summary))
        var score = 0
        for term in terms {
            if title.contains(where: { matches($0, term) }) { score += 3 }
            if keywords.contains(where: { matches($0, term) }) { score += 2 }
            if summary.contains(where: { matches($0, term) }) { score += 1 }
        }
        return score
    }

    /// Same word, or one starts the other, for words of 3 letters or more ("tab" and "tabs").
    private static func matches(_ word: String, _ term: String) -> Bool {
        guard word.count >= 3, term.count >= 3 else { return word == term }
        return word.hasPrefix(term) || term.hasPrefix(word)
    }

    /// The text's words, plus English words for common Spanish ones, so a Spanish "close the tabs"
    /// finds Close Tab. Short filler words are left out.
    static func expandedTerms(_ text: String) -> Set<String> {
        var terms = Set<String>()
        for word in words(text) where word.count >= 3 && !fillerWords.contains(word) {
            terms.insert(word)
            for (stem, english) in spanishStems where word.hasPrefix(stem) {
                terms.formUnion(english)
            }
        }
        return terms
    }

    static let fillerWords: Set<String> = ["the", "and", "all", "for", "las", "los", "del", "que", "con", "una", "uno", "por", "para", "todas", "todos", "esta", "este", "from", "with", "this", "that"]

    /// Folded Spanish word starts and the English words of command titles they mean.
    static let spanishStems: [(String, [String])] = [
        ("cerr", ["close"]), ("cier", ["close"]), ("abr", ["open"]), ("nuev", ["new"]), ("pestan", ["tab"]),
        ("pagin", ["page"]), ("recarg", ["reload"]), ("actualiz", ["reload", "update"]), ("histori", ["history"]),
        ("borr", ["clear", "delete"]), ("limpi", ["clear"]), ("elimin", ["delete", "remove"]), ("descarg", ["download"]),
        ("favorit", ["favorite"]), ("marcador", ["bookmark", "favorite"]), ("perfil", ["profile"]), ("ajuste", ["settings"]),
        ("configur", ["settings"]), ("busc", ["search"]), ("atras", ["back"]), ("volv", ["back"]), ("vuelv", ["back", "reopen"]), ("adelant", ["forward"]),
        ("agrand", ["zoom", "bigger"]), ("achic", ["zoom", "smaller"]), ("divid", ["split"]), ("pantalla", ["split", "screen"]),  // english-check: ignore
        ("barra", ["sidebar"]), ("lateral", ["sidebar"]), ("cambi", ["switch"]), ("mostr", ["show"]), ("muestr", ["show"]),
        ("ocult", ["hide"]), ("silenci", ["mute"]), ("copi", ["copy"]), ("enlace", ["link"]), ("permis", ["permissions"]),
        ("atajo", ["shortcuts"]), ("teclado", ["keyboard"]), ("reabr", ["reopen"]), ("restaur", ["restore", "reopen"]),
        ("anuncio", ["ads"]), ("publicidad", ["ads"]), ("bloque", ["block"]), ("sitio", ["site"]), ("certificado", ["certificate"]),  // english-check: ignore
        ("novedad", ["new"]), ("galleta", ["cookies"]), ("ventana", ["window"]), ("deslizar", ["swipe"]), ("salir", ["quitting"]),  // english-check: ignore
    ]

    // MARK: Prompt

    /// What the model is told once per session. English works best for it; it answers in any language.
    public static let instructions = """
        You turn a request typed into a web browser's command bar into browser commands. \
        The request can be in any language. Use only the commands listed in the prompt. \
        For commands marked [tabs], put the words that pick the tabs in "tabs": a site or words of their titles, \
        like "youtube"; "all" for every tab; or leave it empty for the current tab. Never write tab ids. \
        Put other values in "arguments", using the argument names and choices listed. \
        If no listed command does what the request asks, answer with the single command "none". \
        Write "summary" as one short sentence in the request's language that says what will happen.
        """

    /// The prompt for one request: the candidate commands, with their arguments and choices, then the request.
    public static func prompt(for request: String, candidates: [CommandDescriptor],
                              choices: (CommandDescriptor) -> [CommandChoice] = { _ in [] }) -> String {
        var lines = ["Commands:"]
        for descriptor in candidates {
            lines.append(line(for: descriptor, choices: choices(descriptor)))
        }
        lines.append("")
        lines.append("Request: \(request.trimmingCharacters(in: .whitespacesAndNewlines))")
        return lines.joined(separator: "\n")
    }

    static func line(for descriptor: CommandDescriptor, choices: [CommandChoice]) -> String {
        var line = "- \(descriptor.id): \(descriptor.title). \(descriptor.summary)"
        if tabCommands.contains(descriptor.id) { line += " [tabs]" }
        let arguments = descriptor.arguments.filter { !(tabCommands.contains(descriptor.id) && $0.name == "id") }
        if !arguments.isEmpty {
            line += " Arguments: " + arguments.map { "\($0.name) (\($0.kind.rawValue)): \($0.summary)" }.joined(separator: "; ")
        }
        if !choices.isEmpty {
            line += " Choices: " + choices.prefix(8).map(\.title).joined(separator: ", ")
        }
        return line
    }

    // MARK: Text

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func words(_ text: String) -> [String] {
        fold(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }
}
