import Foundation

/// How an agent points at an element: a ref from `page.find`, a CSS selector or the words it shows.
public struct PageTarget: Hashable, Sendable, Encodable {
    public var ref: String?
    public var selector: String?
    /// Words the element shows, or its label, placeholder or name.
    public var match: String?
    /// Prefer fields that take text (for `page.type`).
    public var editable: Bool?

    public init(ref: String? = nil, selector: String? = nil, match: String? = nil, editable: Bool? = nil) {
        self.ref = ref.flatMap(Self.nonEmpty)
        self.selector = selector.flatMap(Self.nonEmpty)
        self.match = match.flatMap(Self.nonEmpty)
        self.editable = editable
    }

    public var isEmpty: Bool { ref == nil && selector == nil && match == nil }

    private static func nonEmpty(_ s: String) -> String? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public enum ScrollDirection: String, CaseIterable, Hashable, Sendable, Encodable {
    case up, down, left, right, top, bottom
}

/// A step of an action done with real input: see `PageAction.input(element:step:)`.
public enum PageStep: String, Hashable, Sendable, Encodable {
    case prepare, finish
}

/// What agents do inside a page: find elements, click, type and scroll. Pure, so the arguments and
/// the script are checked on Linux. WebEngine runs `PageAction.script` in its own script world,
/// where the page can't see or change it, with `input` as its one argument, in the page and in
/// each of its frames (see `PageFrames`).
public enum PageAction: Hashable, Sendable {
    case find(match: String?, selector: String?, limit: Int)
    /// `trusted`: real mouse events where WebKit takes them, else events made in the page.
    case click(PageTarget, trusted: Bool)
    /// `trusted`: the Mac's text input where WebKit takes it, else the page's editing commands.
    case type(text: String, target: PageTarget?, clear: Bool, submit: Bool, trusted: Bool)
    case scroll(direction: ScrollDirection?, amount: Int?, target: PageTarget?)
    /// A key press made in the page, on the target or the focused element.
    case press(PageKey, target: PageTarget?)

    public static let defaultFindLimit = 30
    public static let maxFindLimit = 200

    /// Reads `page.find`, `page.click`, `page.type`, `page.scroll` or `page.press`. Nil for any other command.
    public init?(_ invocation: CommandInvocation) throws {
        switch invocation.id {
        case .pageFind:
            let limit = invocation.integer("limit") ?? Self.defaultFindLimit
            guard (1...Self.maxFindLimit).contains(limit) else { throw CommandError.invalidValue("limit (1 to \(Self.maxFindLimit))", String(limit)) }
            let target = PageTarget(selector: invocation.string("selector"), match: invocation.string("text"))
            self = .find(match: target.match, selector: target.selector, limit: limit)
        case .pageClick:
            let target = try PageTarget(ref: Self.ref(invocation), selector: invocation.string("selector"), match: invocation.string("text"))
            guard !target.isEmpty else { throw CommandError.missingArgument("ref, selector or text") }
            self = .click(target, trusted: invocation.boolean("trusted") ?? true)
        case .pageType:
            let target = try PageTarget(ref: Self.ref(invocation), selector: invocation.string("selector"), match: invocation.string("field"), editable: true)
            self = .type(
                text: invocation.string("text") ?? "",
                target: target.isEmpty ? nil : target,
                clear: invocation.boolean("clear") ?? true,
                submit: invocation.boolean("submit") ?? false,
                trusted: invocation.boolean("trusted") ?? true
            )
        case .pageScroll:
            var direction: ScrollDirection?
            if let raw = invocation.string("direction") {
                guard let parsed = ScrollDirection(rawValue: raw.lowercased()) else {
                    throw CommandError.invalidValue("direction (\(ScrollDirection.allCases.map(\.rawValue).joined(separator: ", ")))", raw)
                }
                direction = parsed
            }
            let amount = invocation.integer("amount")
            if let amount, amount <= 0 { throw CommandError.invalidValue("amount of pixels", String(amount)) }
            let target = try PageTarget(ref: Self.ref(invocation), selector: invocation.string("selector"))
            // Without an element, scrolling means scrolling the page down.
            self = .scroll(direction: direction ?? (target.isEmpty ? .down : nil), amount: amount, target: target.isEmpty ? nil : target)
        case .pagePress:
            guard let raw = invocation.string("key"), !raw.trimmingCharacters(in: .whitespaces).isEmpty else { throw CommandError.missingArgument("key") }
            guard let key = PageKey(parsing: raw) else { throw CommandError.invalidValue("key (like Enter, Tab, ArrowDown or cmd+a)", raw) }
            let target = try PageTarget(ref: Self.ref(invocation), selector: invocation.string("selector"), match: invocation.string("text"))
            self = .press(key, target: target.isEmpty ? nil : target)
        default:
            return nil
        }
    }

    /// The `ref` argument, if it reads as one: `e12` in the page itself, `f2:e12` in a frame.
    private static func ref(_ invocation: CommandInvocation) throws -> String? {
        guard let ref = invocation.string("ref"), !ref.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard PageRef(ref) != nil else { throw CommandError.invalidValue("ref (like e12 or f2:e12)", ref) }
        return ref
    }

    /// Whether the page may navigate afterwards, so the caller waits for it to settle.
    public var mayNavigate: Bool {
        switch self {
        case .click: true
        case .type(_, _, _, let submit, _): submit
        // Enter submits forms and follows links; Space presses buttons.
        case .press(let key, _): key.key == "Enter" || key.key == " "
        case .find, .scroll: false
        }
    }

    /// The script's one argument, as JSON.
    public var input: String { Self.encode(Input(self)) }

    /// The same action in one frame, aimed at the element with this ref there (`PageRef.element`),
    /// or one step of it when Koru uses real input: `prepare` gets the element ready, `finish`
    /// checks what the real input did.
    public func input(element: String?, step: PageStep? = nil) -> String {
        var input = Input(self)
        if let element { input.target = PageTarget(ref: element) }
        input.phase = step
        return Self.encode(input)
    }

    /// Where the frame is and what it holds: its token, path, viewport and visible frames.
    public static let layoutInput = encode(Input(action: "layout"))
    /// When the page last changed and whether it has loaded, for `page.wait` without a target.
    public static let quietInput = encode(Input(action: "quiet"))
    /// The frame's layout and its text (`read`) or outline (`snapshot`), at most `limit` characters.
    /// Both leave out what a person can't see, where hidden instructions for agents tend to be.
    public static func readInput(_ kind: PageReadKind, limit: Int) -> String {
        var input = Input(action: kind == .text ? "read" : "snapshot")
        input.limit = limit
        return encode(input)
    }

    /// The best element for a target in one frame, so WebEngine can pick among frames.
    public static func locateInput(_ target: PageTarget) -> String {
        var input = Input(action: "find")
        input.match = target.match
        input.selector = target.selector
        input.editable = target.editable
        input.limit = 1
        return encode(input)
    }

    /// Asks a frame to show the point `point` of its child frame `child` (an index of
    /// `window.frames`), and where that point is in its own viewport.
    public static func revealInput(child: Int, point: PagePoint) -> String {
        var input = Input(action: "reveal")
        input.child = child
        input.x = point.x
        input.y = point.y
        return encode(input)
    }

    /// Whether the real input reached the element the last `prepare` or `finish` watched.
    /// A frame whose token changed has moved on to another page: that counts as reached.
    public static func confirmInput(token: String?) -> String {
        var input = Input(action: "confirm")
        input.token = token
        return encode(input)
    }

    /// Asks the frame which form this action would send, and that form's fields (never their
    /// values), so Koru can ask the person before an agent sends a payment or sign-in form
    /// (`SensitiveForm`). Nil for actions that send nothing.
    public func sendsInput(element: String?) -> String? {
        guard mayNavigate else { return nil }
        var input = Input(self)
        input.via = input.action
        input.action = "sends"
        input.text = nil
        if let element { input.target = PageTarget(ref: element) }
        return Self.encode(input)
    }

    /// Presses Return with events made in the page, after typing.
    public static func submitInput(element: String) -> String {
        var input = Input(action: "submit")
        input.target = PageTarget(ref: element)
        return encode(input)
    }

    /// Reads what the script answered: the details as JSON, or the reason it couldn't.
    public static func result(from raw: String) throws -> JSONValue {
        .object(try details(from: raw))
    }

    /// The script's answer as JSON, whether it worked or not. Nil if it isn't JSON.
    public static func answer(_ raw: String) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8))
    }

    /// The details of an answer, or the reason it couldn't.
    public static func details(from raw: String) throws -> [String: JSONValue] {
        try details(of: answer(raw))
    }

    public static func details(of answer: JSONValue?) throws -> [String: JSONValue] {
        guard case .object(var object)? = answer else {
            throw CommandError.unavailable("The page didn't answer. It may still be loading; try again.")
        }
        guard object["ok"] == .bool(true) else {
            throw CommandError.unavailable(object["error"]?.stringValue ?? "The page refused.")
        }
        object["ok"] = nil
        return object
    }

    private static func encode(_ input: Input) -> String {
        JSONCoding.string(input, or: "{}")
    }

    private struct Input: Encodable {
        var action: String
        var match: String?
        var selector: String?
        var editable: Bool?
        var limit: Int?
        var target: PageTarget?
        var text: String?
        var clear: Bool?
        var submit: Bool?
        var direction: ScrollDirection?
        var amount: Int?
        var phase: PageStep?
        var child: Int?
        var x: Double?
        var y: Double?
        var token: String?
        var key: PageKey?
        /// For `sends`: the action it asks about.
        var via: String?

        init(action: String) {
            self.action = action
        }

        init(_ action: PageAction) {
            switch action {
            case .find(let match, let selector, let limit):
                self.action = "find"
                self.match = match
                self.selector = selector
                self.limit = limit
            case .click(let target, _):
                self.action = "click"
                self.target = target
            case .type(let text, let target, let clear, let submit, _):
                self.action = "type"
                self.text = text
                self.target = target
                self.clear = clear
                self.submit = submit
            case .scroll(let direction, let amount, let target):
                self.action = "scroll"
                self.direction = direction
                self.amount = amount
                self.target = target
            case .press(let key, let target):
                self.action = "press"
                self.key = key
                self.target = target
            }
        }
    }
}

extension PageAction {
    /// The body of an async function with one argument, `input` (JSON from `PageAction.input`).
    /// It answers a JSON string: `{"ok":true,...}` or `{"ok":false,"error":"..."}`.
    /// Refs live in this script world only, so the page can't read or fake them.
    /// It never reads the value of a password field.
    public static let script = [findScript, inputScript, readingScript, keysScript, dispatchScript].joined(separator: "\n")

    /// Part of `script`: reads the input, runs the action and answers.
    static let dispatchScript = #"""
    try {
      const o = JSON.parse(input);
      let out;
      switch (o.action) {
        case 'find': {
          const all = search(o);
          const q = o.match ? clean(o.match, 500).toLowerCase() : '';
          const elements = all.slice(0, o.limit).map((el) => {
            const d = describe(el);
            if (q) d.score = score(el, q);
            return d;
          });
          out = Object.assign(layout(), { count: all.length, elements });
          break;
        }
        case 'click': out = o.phase === 'prepare' ? await press(o.target) : await click(o.target); break;
        case 'type': out = type(o); break;
        case 'scroll': out = scroll(o); break;
        case 'press': out = pressKey(o); break;
        case 'quiet': out = quiet(); break;
        case 'layout': out = layout(); break;
        case 'read': out = Object.assign(layout(), { text: textIn(document.body, o.limit || 200000) }); break;
        case 'snapshot': out = Object.assign(layout(), { snapshot: snapshot(o.limit || 200000) }); break;
        case 'reveal': out = reveal(o); break;
        case 'confirm': {
          const w = K.watch;
          const seen = (!!o.token && o.token !== K.token) || !!(w && w.seen);
          if (seen && w) w.stop();
          out = { seen };
          break;
        }
        case 'submit': submitFrom(resolve(o.target)); out = {}; break;
        case 'sends': out = sends(o); break;
        default: throw new Error('Unknown action ' + o.action);
      }
      out.ok = true;
      return JSON.stringify(out);
    } catch (e) {
      return JSON.stringify({ ok: false, error: String((e && e.message) || e) });
    }
    """#
}
