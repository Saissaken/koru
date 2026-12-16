import Foundation

/// A key an agent presses with `page.press`, as the page's keyboard events describe it:
/// `Enter`, `shift+Tab`, `cmd+a`. Names follow the web's `KeyboardEvent.key`, so `Delete` deletes
/// after the caret and `Backspace` before it.
public struct PageKey: Hashable, Sendable, Encodable {
    /// `KeyboardEvent.key`: `Enter`, `ArrowDown`, `a`, `A` with Shift, `" "` for Space.
    public var key: String
    /// `KeyboardEvent.code`: `Enter`, `KeyA`, `Digit1`, `Space`; empty for other characters.
    public var code: String
    /// The legacy `keyCode` many pages still read.
    public var keyCode: Int
    public var shift = false
    public var control = false
    public var option = false
    public var command = false

    /// Keys with a name, by every spelling agents use, lower-cased: (key, code, keyCode).
    static let named: [String: (key: String, code: String, keyCode: Int)] = {
        var keys: [String: (key: String, code: String, keyCode: Int)] = [:]
        let table: [(names: [String], key: String, keyCode: Int)] = [
            (["enter", "return"], "Enter", 13),
            (["escape", "esc"], "Escape", 27),
            (["tab"], "Tab", 9),
            (["backspace"], "Backspace", 8),
            (["delete", "del", "forwarddelete"], "Delete", 46),
            (["arrowleft", "left"], "ArrowLeft", 37),
            (["arrowup", "up"], "ArrowUp", 38),
            (["arrowright", "right"], "ArrowRight", 39),
            (["arrowdown", "down"], "ArrowDown", 40),
            (["pageup", "pgup"], "PageUp", 33),
            (["pagedown", "pgdn"], "PageDown", 34),
            (["home"], "Home", 36),
            (["end"], "End", 35),
        ]
        for entry in table {
            for name in entry.names { keys[name] = (entry.key, entry.key, entry.keyCode) }
        }
        for name in ["space", "spacebar"] { keys[name] = (" ", "Space", 32) }
        for n in 1...12 { keys["f\(n)"] = ("F\(n)", "F\(n)", 111 + n) }
        return keys
    }()

    /// Reads `Enter`, `shift+tab`, `cmd+a`, `ArrowDown` or `+`. Nil if it isn't a key.
    public init?(parsing text: String) {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        var parts = text.split(separator: "+", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
        // A trailing "+" is the plus key: "shift++" splits into ["shift", "", ""], "+" into ["", ""].
        if parts.count >= 2, parts[parts.count - 1].isEmpty, parts[parts.count - 2].isEmpty {
            parts.removeLast(2)
            parts.append("+")
        }
        guard let last = parts.popLast(), !last.isEmpty else { return nil }
        key = last
        code = ""
        keyCode = 0
        for part in parts {
            switch part.lowercased() {
            case "shift", "⇧": shift = true
            case "ctrl", "control", "⌃": control = true
            case "opt", "option", "alt", "⌥": option = true
            case "cmd", "command", "meta", "⌘": command = true
            default: return nil
            }
        }
        if let named = Self.named[last.lowercased()] {
            key = named.key
            code = named.code
            keyCode = named.keyCode
        } else if last.count == 1 {
            character(last)
        } else {
            return nil
        }
    }

    /// One character: letters and digits get their code, and a capital letter means Shift.
    private mutating func character(_ text: String) {
        let lower = text.lowercased()
        let isLetter = lower != lower.uppercased()
        if text != lower { shift = true }
        key = isLetter && shift ? lower.uppercased() : (isLetter ? lower : text)
        guard lower.unicodeScalars.count == 1, let ascii = lower.unicodeScalars.first, ascii.isASCII else { return }
        let value = Int(ascii.value)
        if (97...122).contains(value) {
            code = "Key" + lower.uppercased()
            keyCode = value - 32
        } else if (48...57).contains(value) {
            code = "Digit" + lower
            keyCode = value
        }
    }

    /// Whether the key puts a character into a field: one character, without ⌘, ⌃ or ⌥.
    public var isCharacter: Bool { key.count == 1 && !command && !control && !option }

    /// `shift+cmd+a`, for answers.
    public var text: String {
        var parts: [String] = []
        if control { parts.append("ctrl") }
        if option { parts.append("opt") }
        if shift { parts.append("shift") }
        if command { parts.append("cmd") }
        return (parts + [key == " " ? "Space" : key]).joined(separator: "+")
    }
}

/// What `page.wait` waits for. Koru asks the page every so often until it's true or time is up.
public struct PageWait: Hashable, Sendable {
    /// Words or a selector to wait for; empty means: until the page has loaded and is quiet.
    public var target: PageTarget
    /// Wait until the target is gone instead.
    public var gone: Bool
    public var timeout: Duration

    public static let defaultTimeout = 10
    public static let maxTimeout = 30
    /// How often Koru asks the page.
    public static let interval: Duration = .milliseconds(150)
    /// How long the page must go without changes to count as settled.
    public static let quietMilliseconds = 500

    public init(target: PageTarget = PageTarget(), gone: Bool = false, timeout seconds: Int = PageWait.defaultTimeout) {
        self.target = target
        self.gone = gone
        self.timeout = .seconds(seconds)
    }

    /// Reads `page.wait`. Nil for any other command.
    public init?(_ invocation: CommandInvocation) throws {
        guard invocation.id == .pageWait else { return nil }
        let seconds = invocation.integer("timeout") ?? Self.defaultTimeout
        guard (1...Self.maxTimeout).contains(seconds) else { throw CommandError.invalidValue("timeout (1 to \(Self.maxTimeout) seconds)", String(seconds)) }
        let target = PageTarget(selector: invocation.string("selector"), match: invocation.string("text"))
        let gone = invocation.boolean("gone") ?? false
        if gone, target.isEmpty { throw CommandError.missingArgument("text or selector, to wait until it's gone") }
        self.init(target: target, gone: gone, timeout: seconds)
    }

    /// Whether this wait only waits for the page to load and settle.
    public var isSettle: Bool { target.isEmpty }

    /// The script's input for one look: the best match in a frame, or the page's quiet time.
    public var probeInput: String { isSettle ? PageAction.quietInput : PageAction.locateInput(target) }

    /// Whether a merged `find` answer (`PageFrames.mergeFind`) meets the wait.
    public func isMet(byFind merged: JSONValue) -> Bool {
        let found: Bool
        if case .array(let elements)? = merged["elements"] { found = !elements.isEmpty } else { found = false }
        return gone ? !found : found
    }

    /// Whether the page's answer to `quietInput` says it has loaded and gone quiet.
    public static func isSettled(_ answer: JSONValue?) -> Bool {
        guard let details = try? PageAction.details(of: answer), details["ready"] == .bool(true),
              case .number(let quiet)? = details["quietFor"] else { return false }
        return quiet >= Double(quietMilliseconds)
    }

    /// What the agent reads when time is up.
    public func timedOut(after seconds: Int) -> String {
        let what = target.selector.map { "selector \($0)" } ?? target.match.map { "\"\($0)\"" } ?? "the page"
        if isSettle { return "The page was still loading after \(seconds) s." }
        return gone ? "Waited \(seconds) s: \(what) is still on the page." : "Waited \(seconds) s: \(what) didn't show on the page. Try page_read or page_find."
    }
}
