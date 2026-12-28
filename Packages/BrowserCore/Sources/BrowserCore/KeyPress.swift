import Foundation

/// One key press as the keyboard layout reports it, read in the ways a shortcut can mean it.
///
/// Koru's default keys are written for a US layout. On many others (Spanish, Latin American,
/// German, French) `[`, `]`, `\`, `=` or `;` need ⌥ or ⇧, and on French the number row types
/// `&é"'(` without ⇧. So a press is tried as the chord it makes, then as the character the held
/// ⌥/⇧ type, then as the number at that key's place on the number row.
public struct KeyPress: Hashable, Sendable {
    /// The modifiers held down.
    public var modifiers: KeyChord.Modifiers
    /// What the key types with no modifiers on the current layout.
    public var base: String
    /// What the key types with the held ⌥ and ⇧ (not ⌘ or ⌃), if it differs from `base`.
    public var typed: String?
    /// 1–9 or 0 when the key sits on the number row, wherever the layout puts the numbers.
    public var numberRowDigit: Int?

    public init(modifiers: KeyChord.Modifiers, base: String, typed: String? = nil, numberRowDigit: Int? = nil) {
        self.modifiers = modifiers
        self.base = base
        self.typed = typed
        self.numberRowDigit = numberRowDigit
    }

    /// The chords this press can stand for, most literal first. A shortcut runs on the first one bound.
    public var chords: [KeyChord] {
        var result = [KeyChord(base, modifiers)]
        // ⌥5 types "[" on German: ⌥⌘5 is ⌘[. Letters and digits aren't read this way, so ⇧⌘N stays ⇧⌘N.
        if let typed, typed.count == 1, let scalar = typed.unicodeScalars.first,
           !CharacterSet.alphanumerics.contains(scalar), !CharacterSet.whitespacesAndNewlines.contains(scalar),
           !CharacterSet.controlCharacters.contains(scalar), !modifiers.isDisjoint(with: [.option, .shift]) {
            result.append(KeyChord(typed, modifiers.subtracting([.option, .shift])))
        }
        // The "&" key on French is the 1 key: ⌘& selects the first tab, like Safari.
        if let digit = numberRowDigit, (0...9).contains(digit), base != String(digit) {
            result.append(KeyChord(String(digit), modifiers))
        }
        var seen = Set<KeyChord>()
        return result.filter { seen.insert($0).inserted }
    }
}

extension Shortcuts {
    /// The command a key press runs on any keyboard layout, if any.
    public func invocation(for press: KeyPress) -> CommandInvocation? {
        for chord in press.chords {
            if let invocation = invocation(for: chord) { return invocation }
        }
        return nil
    }
}
