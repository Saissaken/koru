import Foundation

// Keyboard shortcuts. Every shortcut runs a command, so any command can have one, several or none.
// Koru ships defaults; the user's changes are stored on top of them and can be reset.

/// A key with its modifiers, like ⇧⌘T. Written as text like `cmd+shift+t` in files, MCP and the CLI.
public struct KeyChord: Hashable, Sendable, Codable, CustomStringConvertible {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)
    }

    /// One character in lower case (`t`, `[`, `1`) or a key name from `KeyChord.namedKeys` (`tab`, `left`, `f5`).
    public let key: String
    public let modifiers: Modifiers

    /// Named keys and how menus draw them.
    public static let namedKeys: [String: String] = {
        var keys: [String: String] = [
            "tab": "⇥", "return": "↩", "space": "Space", "escape": "⎋", "delete": "⌫", "forwardDelete": "⌦",
            "left": "←", "right": "→", "up": "↑", "down": "↓",
            "home": "↖", "end": "↘", "pageUp": "⇞", "pageDown": "⇟",
        ]
        for n in 1...20 { keys["f\(n)"] = "F\(n)" }
        return keys
    }()

    /// Keeps one spelling per chord: the key as typed without Shift, and Shift as a modifier,
    /// so ⇧⌘] is `shift+cmd+]`. Shifted symbols of a US keyboard are read the same way (`cmd+}`).
    public init(_ key: String, _ modifiers: Modifiers) {
        var finalModifiers = modifiers
        var finalKey = key.lowercased()
        if let named = Self.namedKeys.keys.first(where: { $0.caseInsensitiveCompare(key) == .orderedSame }) {
            finalKey = named
        } else if let unshifted = Self.shiftedSymbols[key] {
            finalKey = unshifted
            finalModifiers.insert(.shift)
        }
        self.key = finalKey
        self.modifiers = finalModifiers
    }

    private static let shiftedSymbols: [String: String] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
    ]

    /// Reads `cmd+shift+t`, `ctrl+tab`, `cmd++` or `⇧⌘T`. Nil if it isn't a chord.
    public init?(parsing text: String) {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        var modifiers: Modifiers = []
        var rest = Substring(text)
        // Symbol form: ⌃⌥⇧⌘ then the key.
        while let first = rest.first, let modifier = Self.symbolModifiers[first], rest.count > 1 {
            modifiers.insert(modifier)
            rest = rest.dropFirst()
        }
        var parts = rest.split(separator: "+", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
        // A trailing "+" is the plus key: "cmd++" splits into ["cmd", "", ""].
        if parts.count >= 2, parts[parts.count - 1].isEmpty, parts[parts.count - 2].isEmpty {
            parts.removeLast(2)
            parts.append("+")
        }
        guard let last = parts.popLast(), !last.isEmpty else { return nil }
        for part in parts {
            guard let modifier = Self.modifierNames[part.lowercased()] else { return nil }
            modifiers.insert(modifier)
        }
        let key: String
        if let named = Self.namedKeys.first(where: { $0.key.caseInsensitiveCompare(last) == .orderedSame || $0.value == last }) {
            key = named.key
        } else if last.count == 1 {
            key = last
        } else {
            return nil
        }
        self.init(key, modifiers)
        // A key that joins the "+" before it (a lone combining mark like U+031F) couldn't be read back from `text`.
        guard Self.namedKeys[self.key] != nil || ("+" + self.key).count == 2 else { return nil }
    }

    private static let modifierNames: [String: Modifiers] = [
        "cmd": .command, "command": .command, "⌘": .command,
        "ctrl": .control, "control": .control, "⌃": .control,
        "opt": .option, "option": .option, "alt": .option, "⌥": .option,
        "shift": .shift, "⇧": .shift,
    ]
    private static let symbolModifiers: [Character: Modifiers] = ["⌃": .control, "⌥": .option, "⇧": .shift, "⌘": .command]

    /// `ctrl+opt+shift+cmd+t`: the stable text form, in the Mac's modifier order.
    public var text: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("ctrl") }
        if modifiers.contains(.option) { parts.append("opt") }
        if modifiers.contains(.shift) { parts.append("shift") }
        if modifiers.contains(.command) { parts.append("cmd") }
        return (parts + [key]).joined(separator: "+")
    }

    /// `⌃⌥⇧⌘T`, as menus show it.
    public var symbols: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + (Self.namedKeys[key] ?? key.uppercased())
    }

    public var description: String { symbols }

    /// Function keys work alone; other keys need ⌘ or ⌃, or they'd get in the way of typing.
    public var hasEnoughModifiers: Bool {
        isFunctionKey || modifiers.contains(.command) || modifiers.contains(.control)
    }

    public var isFunctionKey: Bool { key.count > 1 && key.hasPrefix("f") && Int(key.dropFirst()) != nil }

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let chord = KeyChord(parsing: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a shortcut: \(raw)"))
        }
        self = chord
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }
}

/// The keys that run one command.
public struct ShortcutBinding: Hashable, Codable, Sendable {
    public var invocation: CommandInvocation
    public var chords: [KeyChord]

    public init(_ invocation: CommandInvocation, _ chords: [KeyChord]) {
        self.invocation = invocation
        self.chords = chords
    }

    init(_ id: CommandID, _ arguments: [String: CommandValue] = [:], _ chords: String...) {
        self.init(CommandInvocation(id, arguments), chords.compactMap(KeyChord.init(parsing:)))
    }
}

public enum ShortcutError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidChord(String)
    case needsModifier(KeyChord)
    case reserved(KeyChord, String)
    case conflict(KeyChord, CommandInvocation)

    public var description: String {
        switch self {
        case .invalidChord(let text): "\"\(text)\" isn't a shortcut. Write it like cmd+shift+k."
        case .needsModifier(let chord): "\(chord) needs ⌘ or ⌃, or it would get in the way of typing."
        case .reserved(let chord, let use): "\(chord) is kept for \(use)."
        case .conflict(let chord, let other): "\(chord) already runs \(other.id). Take it over to move it here."
        }
    }
}

/// Every keyboard shortcut: Koru's defaults with the user's changes on top.
public struct Shortcuts: Hashable, Codable, Sendable {
    /// Commands whose keys the user changed, with all their keys. An empty list means none.
    public private(set) var changed: [ShortcutBinding]

    public init(changed: [ShortcutBinding] = []) {
        self.changed = changed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        changed = (try? c.decodeIfPresent([ShortcutBinding].self, forKey: .changed)) ?? []
    }

    /// What Koru ships with: the usual Mac browser keys.
    public static let defaults: [ShortcutBinding] = {
        var list: [ShortcutBinding] = [
            .init(.tabsNew, [:], "cmd+t"),
            .init(.tabsEditAddress, [:], "cmd+l"),
            .init(.tabsReopen, [:], "cmd+shift+t"),
            .init(.tabsPasteAndGo, [:], "opt+cmd+v"),
            .init(.tabsClose, [:], "cmd+w"),
            .init(.tabsCopyLink, [:], "shift+cmd+c"),
            .init(.tabsNext, [:], "opt+cmd+down", "shift+cmd+]"),
            .init(.tabsPrevious, [:], "opt+cmd+up", "shift+cmd+["),
            .init(.tabsRecentNext, [:], "ctrl+tab"),
            .init(.tabsRecentPrevious, [:], "ctrl+shift+tab"),
            .init(.favoritesToggle, [:], "cmd+d"),
            .init(.libraryShow, [:], "cmd+y"),
            .init(.sidebarToggle, [:], "cmd+s"),
            .init(.downloadsShow, [:], "cmd+opt+l"),
            .init(.splitOpen, [:], "cmd+\\"),
            .init(.splitClose, [:], "cmd+opt+\\"),
            .init(.splitFocusOther, [:], "ctrl+cmd+\\"),
            .init(.splitResize, ["by": .integer(-5)], "ctrl+opt+cmd+left"),
            .init(.splitResize, ["by": .integer(5)], "ctrl+opt+cmd+right"),
            .init(.pageReload, [:], "cmd+r"),
            .init(.pageLinkHints, [:], "cmd+j"),
            .init(.pageLinkHints, ["newTab": .boolean(true)], "shift+cmd+j"),
            .init(.readerToggle, [:], "shift+cmd+r"),
            .init(.mediaPictureInPicture, [:], "ctrl+cmd+p"),
            .init(.mediaSpeedUp, [:], "ctrl+cmd+."),
            .init(.mediaSlowDown, [:], "ctrl+cmd+,"),
            .init(.mediaResetSpeed, [:], "ctrl+cmd+0"),
            .init(.screenshotCapture, [:], "shift+cmd+2"),
            .init(.pageBack, [:], "cmd+["),
            .init(.pageForward, [:], "cmd+]"),
            .init(.pageZoomIn, [:], "cmd+=", "shift+cmd+="),
            .init(.pageZoomOut, [:], "cmd+-"),
            .init(.pageActualSize, [:], "cmd+0"),
            .init(.profilesNew, [:], "opt+shift+cmd+n"),
            .init(.profilesNext, [:], "opt+cmd+right"),
            .init(.profilesPrevious, [:], "opt+cmd+left"),
            .init(.settingsOpen, [:], "cmd+,"),
            .init(.privateOpen, [:], "shift+cmd+n"),
            .init(.windowNew, [:], "cmd+n"),
            .init(.pagePrint, [:], "cmd+p"),
            .init(.pageFindText, [:], "cmd+f"),
            .init(.pageFindNext, [:], "cmd+g"),
            .init(.pageFindPrevious, [:], "shift+cmd+g"),
            .init(.spellingShowPanel, [:], "shift+cmd+;"),
            .init(.spellingCheckNow, [:], "cmd+;"),
            .init(.pageInspect, [:], "opt+cmd+i"),
            .init(.devShowConsole, [:], "opt+cmd+c"),
            .init(.devEmptyCaches, [:], "opt+cmd+e"),
            .init(.devResponsive, [:], "opt+cmd+r"),
            .init(.darkPagesToggleForSite, [:], "shift+cmd+d"),
        ]
        for n in 1...9 {
            list.append(.init(.tabsSelectPosition, ["position": .integer(n)], "cmd+\(n)"))
        }
        for n in 1...9 {
            list.append(.init(.profilesSwitchPosition, ["position": .integer(n)], "ctrl+\(n)"))
        }
        return list
    }()

    /// Keys macOS or the Edit menu already use. They can't run a command.
    public static let reserved: [KeyChord: String] = {
        let uses: [(String, String)] = [
            ("cmd+q", "Quit"), ("cmd+h", "Hide"), ("opt+cmd+h", "Hide Others"), ("cmd+m", "Minimize"),
            ("shift+cmd+w", "Close Window"), ("ctrl+cmd+f", "Full Screen"),
            ("cmd+c", "Copy"), ("cmd+v", "Paste"), ("cmd+x", "Cut"), ("cmd+a", "Select All"),
            ("cmd+z", "Undo"), ("shift+cmd+z", "Redo"),
            ("cmd+tab", "switching apps"), ("cmd+space", "Spotlight"), ("cmd+`", "switching windows"),
        ]
        return Dictionary(uniqueKeysWithValues: uses.compactMap { text, use in KeyChord(parsing: text).map { ($0, use) } })
    }()

    /// Every command that has at least one key, in the order of the defaults, then the user's additions.
    public var bindings: [ShortcutBinding] {
        var result: [ShortcutBinding] = []
        var placed = Set<CommandInvocation>()
        // A key the user gave a command stays theirs when a later build makes it another's default.
        let taken = Set(changed.flatMap(\.chords))
        for binding in Self.defaults {
            if let mine = changed.first(where: { $0.invocation == binding.invocation }) {
                if !mine.chords.isEmpty { result.append(mine) }
            } else {
                var binding = binding
                binding.chords.removeAll { taken.contains($0) }
                if !binding.chords.isEmpty { result.append(binding) }
            }
            placed.insert(binding.invocation)
        }
        result += changed.filter { !placed.contains($0.invocation) && !$0.chords.isEmpty }
        return result
    }

    public func chords(for invocation: CommandInvocation) -> [KeyChord] {
        if let mine = changed.first(where: { $0.invocation == invocation }) { return mine.chords }
        let taken = Set(changed.flatMap(\.chords))
        return (Self.defaults.first { $0.invocation == invocation }?.chords ?? []).filter { !taken.contains($0) }
    }

    public static func defaultChords(for invocation: CommandInvocation) -> [KeyChord] {
        defaults.first { $0.invocation == invocation }?.chords ?? []
    }

    /// The command a key runs, if any.
    public func invocation(for chord: KeyChord) -> CommandInvocation? {
        bindings.first { $0.chords.contains(chord) }?.invocation
    }

    /// Whether the user changed this command's keys.
    public func isChanged(_ invocation: CommandInvocation) -> Bool {
        chords(for: invocation) != Self.defaultChords(for: invocation)
    }

    /// Why `chord` can't be added to `invocation`, or nil if it can.
    public func problem(adding chord: KeyChord, to invocation: CommandInvocation) -> ShortcutError? {
        if let use = Self.reserved[chord] { return .reserved(chord, use) }
        if !chord.hasEnoughModifiers { return .needsModifier(chord) }
        if let other = self.invocation(for: chord), other != invocation { return .conflict(chord, other) }
        return nil
    }

    /// Adds a key to a command. With `takingOver`, a key another command uses moves here.
    public mutating func add(_ chord: KeyChord, to invocation: CommandInvocation, takingOver: Bool = false) throws {
        switch problem(adding: chord, to: invocation) {
        case .conflict(_, let other)? where takingOver:
            remove(chord, from: other)
        case let problem?:
            throw problem
        case nil:
            break
        }
        var chords = self.chords(for: invocation)
        guard !chords.contains(chord) else { return }
        chords.append(chord)
        set(chords, for: invocation)
    }

    /// Removes one key from a command, or all its keys when `chord` is nil.
    public mutating func remove(_ chord: KeyChord? = nil, from invocation: CommandInvocation) {
        let chords = chord.map { c in self.chords(for: invocation).filter { $0 != c } } ?? []
        set(chords, for: invocation)
    }

    /// Gives a command its default keys again, taking them back from any command that holds one now.
    public mutating func reset(_ invocation: CommandInvocation) {
        changed.removeAll { $0.invocation == invocation }
        let mine = Self.defaultChords(for: invocation)
        // Defaults must not run two commands: take them back from whoever holds them now.
        for (i, binding) in changed.enumerated() {
            changed[i].chords = binding.chords.filter { !mine.contains($0) }
        }
        normalize()
    }

    public mutating func resetAll() { changed = [] }

    private mutating func set(_ chords: [KeyChord], for invocation: CommandInvocation) {
        changed.removeAll { $0.invocation == invocation }
        changed.append(ShortcutBinding(invocation, chords))
        normalize()
    }

    /// Drops changes that equal the defaults, so reset commands don't linger in the file.
    private mutating func normalize() {
        changed.removeAll { $0.chords == Self.defaultChords(for: $0.invocation) }
    }
}

extension CommandInvocation {
    /// Builds an invocation from a command id and its arguments written as a JSON object,
    /// as `shortcuts.set` takes them. Nil or empty text means no arguments.
    public init(_ id: CommandID, argumentsJSON: String?) throws {
        let text = argumentsJSON?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { self.init(id); return }
        guard let arguments = try? JSONDecoder().decode([String: CommandValue].self, from: Data(text.utf8)) else {
            throw CommandError.invalidValue("arguments object", text)
        }
        self.init(id, arguments)
    }
}

/// One line of `shortcuts.list`.
public struct ShortcutInfo: Codable, Hashable, Sendable {
    public var command: CommandID
    public var arguments: [String: CommandValue]
    /// Keys as text, like `shift+cmd+t`.
    public var keys: [String]
    /// Keys as menus draw them, like `⇧⌘T`.
    public var symbols: [String]
    public var isChanged: Bool

    public init(_ binding: ShortcutBinding, in shortcuts: Shortcuts) {
        command = binding.invocation.id
        arguments = binding.invocation.arguments
        keys = binding.chords.map(\.text)
        symbols = binding.chords.map(\.symbols)
        isChanged = shortcuts.isChanged(binding.invocation)
    }
}

extension Shortcuts {
    /// Every command with keys, plus the commands whose keys the user removed, for `shortcuts.list`.
    public var infos: [ShortcutInfo] {
        let removed = (Self.defaults.map(\.invocation) + changed.map(\.invocation))
            .filter { chords(for: $0).isEmpty }
        var seen = Set<CommandInvocation>()
        return (bindings + removed.map { ShortcutBinding($0, []) })
            .filter { seen.insert($0.invocation).inserted }
            .map { ShortcutInfo($0, in: self) }
    }
}

extension CommandCatalog {
    /// Whether an agent may add, remove or reset keys for this command. A key runs its command as
    /// the user, so an agent may only touch keys of commands it could run itself; otherwise a
    /// prompt-injected agent could bind ⌘T to `agents.shareSignIn` and wait for the user to press it.
    public func agentMayChangeKeys(of target: CommandInvocation) -> Bool {
        descriptor(target.id)?.availableToAgents == true
    }

    /// Why an agent may not run this `shortcuts.set`, `shortcuts.remove` or `shortcuts.reset`;
    /// nil when it may. A key runs its command as the user, with the user's rules, so an agent's
    /// key carries no arguments: `tabs.new text=file:///…` or `data:` would open what agents may
    /// not open themselves. It takes no key from another command (a silent takeover of ⌘T would
    /// run the agent's choice on the user's next press), and it can't reset every key at once.
    public func agentShortcutRefusal(_ invocation: CommandInvocation) -> String? {
        let keyCommands: Set<CommandID> = [.shortcutsSet, .shortcutsRemove, .shortcutsReset]
        guard keyCommands.contains(invocation.id) else { return nil }
        guard let raw = invocation.string("command") else {
            return invocation.id == .shortcutsReset ? "Only the user can reset every shortcut." : nil
        }
        let target: CommandInvocation
        do {
            target = try CommandInvocation(CommandID(rawValue: raw), argumentsJSON: invocation.string("arguments"))
        } catch {
            return "\(error)"
        }
        guard agentMayChangeKeys(of: target) else { return "Only the user can change the keys of \(raw)." }
        guard target.arguments.isEmpty else { return "Only the user can give a key to a command with arguments." }
        if invocation.boolean("takeOver") == true { return "Only the user can take a key from another command." }
        return nil
    }
}
