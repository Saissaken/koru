import AppKit
import BrowserCore

extension KeyChord {
    /// The chord a key press makes. The key is read without Shift, so ⇧⌘] is `shift+cmd+]` on any layout.
    init?(event: NSEvent) {
        let modifiers = Self.modifiers(of: event)
        if let name = Self.keyNames[event.keyCode] {
            self.init(name, modifiers)
            return
        }
        guard let characters = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers,
              characters.count == 1,
              let scalar = characters.unicodeScalars.first, !CharacterSet.controlCharacters.contains(scalar)
        else { return nil }
        self.init(characters, modifiers)
    }

    /// The ⌃⌥⇧⌘ held during a key press.
    static func modifiers(of event: NSEvent) -> Modifiers {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    /// Hardware key codes of the number row, 1 to 0, on any layout.
    static let numberRowDigits: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9, 29: 0]

    /// Keys that type nothing, by hardware key code.
    private static let keyNames: [UInt16: String] = [
        48: "tab", 36: "return", 76: "return", 49: "space", 53: "escape", 51: "delete", 117: "forwardDelete",
        123: "left", 124: "right", 125: "down", 126: "up", 115: "home", 119: "end", 116: "pageUp", 121: "pageDown",
        122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6", 98: "f7", 100: "f8", 101: "f9", 109: "f10",
        103: "f11", 111: "f12", 105: "f13", 107: "f14", 113: "f15", 106: "f16", 64: "f17", 79: "f18", 80: "f19", 90: "f20",
    ]

    /// What an `NSMenuItem` takes as its key equivalent.
    var menuKeyEquivalent: String {
        func function(_ code: Int) -> String { String(Character(UnicodeScalar(UInt32(code))!)) }
        switch key {
        case "tab": return "\t"
        case "return": return "\r"
        case "space": return " "
        case "escape": return "\u{1b}"
        case "delete": return "\u{8}"
        case "forwardDelete": return function(NSDeleteFunctionKey)
        case "left": return function(NSLeftArrowFunctionKey)
        case "right": return function(NSRightArrowFunctionKey)
        case "up": return function(NSUpArrowFunctionKey)
        case "down": return function(NSDownArrowFunctionKey)
        case "home": return function(NSHomeFunctionKey)
        case "end": return function(NSEndFunctionKey)
        case "pageUp": return function(NSPageUpFunctionKey)
        case "pageDown": return function(NSPageDownFunctionKey)
        default:
            if isFunctionKey, let n = Int(key.dropFirst()) { return function(NSF1FunctionKey + n - 1) }
            return key
        }
    }

    var menuModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.command) { flags.insert(.command) }
        return flags
    }
}

extension KeyPress {
    /// A key press read for shortcuts on any keyboard layout. Nil for keys that type nothing printable.
    init?(event: NSEvent) {
        let held = event.modifierFlags.intersection([.option, .shift])
        let typed = held.isEmpty ? nil : event.characters(byApplyingModifiers: held)
        let base: String
        if let literal = KeyChord(event: event) {
            // A named key (tab, left) or the character the key types alone.
            base = KeyChord.namedKeys[literal.key] != nil
                ? literal.key : (event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? literal.key)
        } else if let typed, typed.count == 1 {
            base = typed  // A dead key (` on Spanish) types nothing alone: read what ⌥ or ⇧ make it type.
        } else {
            return nil
        }
        self.init(modifiers: KeyChord.modifiers(of: event), base: base, typed: typed,
                  numberRowDigit: KeyChord.numberRowDigits[event.keyCode])
    }
}
