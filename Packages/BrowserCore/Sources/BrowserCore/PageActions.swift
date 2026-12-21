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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: (try? encoder.encode(input)) ?? Data("{}".utf8), as: UTF8.self)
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
    public static let script = #"""
    const K = globalThis.__koruAgent || (globalThis.__koruAgent = {
      refs: new Map(), ids: new WeakMap(), next: 1,
      // Tells this document apart from others: the same frame can be reached twice, and a frame that
      // navigated has a new one.
      token: Math.random().toString(36).slice(2) + Date.now().toString(36),
    });
    const INTERACTIVE = 'a[href], button, input:not([type="hidden"]), select, textarea, summary, label[for], [role="button"], [role="link"], [role="checkbox"], [role="radio"], [role="switch"], [role="tab"], [role="menuitem"], [role="option"], [role="combobox"], [role="textbox"], [role="searchbox"], [contenteditable=""], [contenteditable="true"], [onclick], [tabindex]:not([tabindex="-1"])';
    const FIELDS = 'input:not([type="hidden"]), textarea, select, [contenteditable=""], [contenteditable="true"]';
    const clean = (s, n) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, n || 120);
    const refOf = (el) => {
      let r = K.ids.get(el);
      if (!r) { r = 'e' + K.next++; K.ids.set(el, r); K.refs.set(r, new WeakRef(el)); }
      return r;
    };
    // The document and every open shadow root in it, so web components' buttons and fields count too.
    let shadowRoots = null;
    const roots = () => {
      if (shadowRoots) return shadowRoots;
      const out = [document];
      for (let i = 0; i < out.length; i++) {
        for (const el of out[i].querySelectorAll('*')) if (el.shadowRoot) out.push(el.shadowRoot);
      }
      return (shadowRoots = out);
    };
    const queryAll = (selector) => roots().flatMap((r) => Array.from(r.querySelectorAll(selector)));
    const isVisible = (el) => {
      if (!el.isConnected) return false;
      // Safari 17.4+ and Chromium; the older option names cover Chromium 105-120.
      if (el.checkVisibility && !el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true, opacityProperty: true, visibilityProperty: true })) return false;
      if (getComputedStyle(el).visibility !== 'visible') return false;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    };
    const onScreen = (el) => { const r = el.getBoundingClientRect(); return r.bottom > 0 && r.right > 0 && r.top < innerHeight && r.left < innerWidth; };
    const inView = (p) => p.x >= 0 && p.y >= 0 && p.x < innerWidth && p.y < innerHeight;
    const isSecret = (el) => el instanceof HTMLInputElement && el.type === 'password';
    const editable = (el) => !!el && (el.isContentEditable || el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement ||
      (el instanceof HTMLInputElement && !['button', 'submit', 'reset', 'checkbox', 'radio', 'file', 'image', 'hidden', 'range', 'color'].includes(el.type)));
    const labelOf = (el) => {
      const aria = el.getAttribute('aria-label');
      if (aria) return aria;
      const by = el.getAttribute('aria-labelledby');
      if (by) {
        const root = el.getRootNode();
        const byId = (id) => (root.getElementById && root.getElementById(id)) || document.getElementById(id);
        const t = by.split(/\s+/).map((id) => byId(id)).filter(Boolean).map((n) => n.innerText).join(' ');
        if (t.trim()) return t;
      }
      if (el.labels && el.labels.length) return Array.from(el.labels).map((l) => l.innerText).join(' ');
      if (el instanceof HTMLInputElement && ['submit', 'button', 'reset'].includes(el.type)) return el.value;
      return el.getAttribute('placeholder') || el.getAttribute('title') || el.getAttribute('alt') || el.getAttribute('name') || '';
    };
    const textOf = (el) => clean(el.innerText || el.textContent);
    const valueOf = (el) => (isSecret(el) || el.value == null) ? '' : String(el.value);
    const describe = (el) => {
      const r = el.getBoundingClientRect();
      const d = { ref: refOf(el), tag: el.tagName.toLowerCase() };
      const role = el.getAttribute('role');
      if (role) d.role = role;
      if (el instanceof HTMLInputElement) d.type = el.type;
      const text = textOf(el);
      if (text) d.text = text;
      const label = clean(labelOf(el));
      if (label && label !== text) d.label = label;
      if (el instanceof HTMLAnchorElement && el.href) d.href = el.href;
      if (el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement) {
        const v = valueOf(el);
        if (v) d.value = clean(v, 200);
      }
      if (el.disabled) d.disabled = true;
      if (el instanceof HTMLInputElement && (el.type === 'checkbox' || el.type === 'radio')) d.checked = el.checked;
      d.box = { x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width), height: Math.round(r.height) };
      d.onScreen = onScreen(el);
      return d;
    };
    const haystack = (el) => (textOf(el) + ' ' + clean(labelOf(el)) + ' ' + valueOf(el)).toLowerCase();
    const score = (el, q) => {
      let s = 0;
      if (textOf(el).toLowerCase() === q || clean(labelOf(el)).toLowerCase() === q) s += 4;
      if (el.matches(INTERACTIVE)) s += 2;
      if (onScreen(el)) s += 1;
      return s;
    };
    const search = (o) => {
      let pool;
      if (o.selector) {
        try { pool = queryAll(o.selector); }
        catch (e) { throw new Error('Not a valid CSS selector: ' + o.selector); }
      } else {
        pool = queryAll(o.editable ? FIELDS : INTERACTIVE);
      }
      pool = pool.filter(isVisible);
      if (o.match) {
        const q = clean(o.match, 500).toLowerCase();
        let found = pool.filter((el) => haystack(el).includes(q));
        if (!found.length && !o.selector && !o.editable && document.body) {
          // Words outside buttons and links: the innermost visible element that shows them.
          found = roots().flatMap((r) => Array.from((r === document ? document.body : r).querySelectorAll('*'))).filter((el) =>
            !['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE'].includes(el.tagName) &&
            String(el.textContent || '').toLowerCase().includes(q) && isVisible(el) && textOf(el).toLowerCase().includes(q) &&
            !Array.from(el.children).some((c) => textOf(c).toLowerCase().includes(q)));
        }
        found.sort((a, b) => score(b, q) - score(a, q));
        return found;
      }
      return o.selector ? pool : pool.filter(onScreen);
    };
    const resolve = (t) => {
      if (t.ref) {
        const w = K.refs.get(t.ref);
        const el = w && w.deref();
        if (!el || !el.isConnected) throw new Error('Ref ' + t.ref + ' is gone; the page changed. Run page_find again.');
        return el;
      }
      const found = search(t);
      if (!found.length) throw new Error('Nothing visible on the page matches ' + JSON.stringify(t.selector || t.match) + '. Try page_find.');
      return found[0];
    };
    // What is at a point, looking inside open shadow roots.
    const deepAt = (x, y) => {
      let el = document.elementFromPoint(x, y);
      while (el && el.shadowRoot) {
        const inner = el.shadowRoot.elementFromPoint(x, y);
        if (!inner || inner === el) break;
        el = inner;
      }
      return el;
    };
    // Whether n is el or inside it, across shadow roots.
    const inside = (el, n) => {
      for (; n; n = n.parentNode || (n instanceof ShadowRoot ? n.host : null)) if (n === el) return true;
      return false;
    };
    const activeDeep = () => {
      let a = document.activeElement;
      while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
      return a;
    };
    // Frames: each runs this script on its own; WebKit tells Koru which frames there are. A frame
    // finds itself in its parent's window.frames, which works across origins, and its parent finds
    // the iframe element that shows it the same way.
    const frameIndex = (el) => {
      for (let i = 0; i < window.length; i++) if (window[i] === el.contentWindow) return i;
      return -1;
    };
    const pathOf = () => {
      const path = [];
      try {
        for (let w = window; w !== w.parent; w = w.parent) {
          const p = w.parent;
          let i = 0;
          while (i < p.length && p[i] !== w) i++;
          // Frames inside shadow roots aren't in window.frames.
          if (i === p.length) return null;
          path.unshift(i);
        }
      } catch (e) { return null; }
      return path;
    };
    // Where an iframe's page starts, in this frame's viewport: inside its border and padding.
    const contentOrigin = (el) => {
      const r = el.getBoundingClientRect(), s = getComputedStyle(el);
      return { x: r.left + el.clientLeft + (parseFloat(s.paddingLeft) || 0), y: r.top + el.clientTop + (parseFloat(s.paddingTop) || 0) };
    };
    const frameElements = () => queryAll('iframe, frame');
    const layout = () => {
      const children = [];
      for (const el of frameElements()) {
        const index = frameIndex(el);
        if (index >= 0 && isVisible(el)) children.push(Object.assign({ index }, contentOrigin(el)));
      }
      const out = { frame: { token: K.token, path: pathOf(), url: location.href }, viewport: { width: innerWidth, height: innerHeight }, children };
      const a = activeDeep();
      const focused = a && (a.tagName === 'IFRAME' || a.tagName === 'FRAME') ? frameIndex(a) : -1;
      if (focused >= 0) out.focused = focused;
      return out;
    };
    // Shows the point (x, y) of child frame `child`, scrolling this frame if needed, and says where it
    // is here and whether the iframe is what's on top there.
    const reveal = (o) => {
      const el = frameElements().find((f) => frameIndex(f) === o.child);
      if (!el) return { hit: false };
      const at = () => { const c = contentOrigin(el); return { x: c.x + o.x, y: c.y + o.y }; };
      let p = at();
      if (!inView(p)) { el.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'instant' }); p = at(); }
      if (!inView(p)) {
        (document.scrollingElement || document.documentElement).scrollBy({ left: p.x - innerWidth / 2, top: p.y - innerHeight / 2, behavior: 'instant' });
        p = at();
      }
      return { point: p, hit: inView(p) && deepAt(p.x, p.y) === el };
    };
    // Notes whether real (trusted) input reaches el, for `confirm`.
    const watch = (el, types, key) => {
      if (K.watch) K.watch.stop();
      const w = { seen: false };
      const on = (e) => { if (e.isTrusted && (!key || e.key === key) && e.composedPath().includes(el)) w.seen = true; };
      for (const t of types) addEventListener(t, on, true);
      w.stop = () => { for (const t of types) removeEventListener(t, on, true); if (K.watch === w) K.watch = null; };
      setTimeout(w.stop, 10000);
      K.watch = w;
    };
    // No requestAnimationFrame: it never fires in a tab that isn't on screen.
    const settle = () => new Promise((done) => setTimeout(done, 0));
    // Gets el ready for a real click and says where to click, in this frame's viewport.
    const press = async (t) => {
      const el = resolve(t);
      el.scrollIntoView({ block: 'center', inline: 'center', behavior: 'instant' });
      await settle();
      const r = el.getBoundingClientRect();
      const p = { x: r.left + r.width / 2, y: r.top + r.height / 2 };
      const top = inView(p) ? deepAt(p.x, p.y) : null;
      const hit = !!top && inside(el, top);
      if (hit) watch(el, ['pointerdown', 'mousedown', 'mouseup', 'click']);
      return { clicked: describe(el), point: p, hit, token: K.token };
    };
    const click = async (t) => {
      const el = resolve(t);
      el.scrollIntoView({ block: 'center', inline: 'center', behavior: 'instant' });
      await settle();
      const d = describe(el);
      const r = el.getBoundingClientRect();
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const top = deepAt(x, y);
      const target = top && inside(el, top) ? top : el;
      const base = { bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y, screenX: x, screenY: y, button: 0 };
      const pointer = Object.assign({ pointerId: 1, pointerType: 'mouse', isPrimary: true }, base);
      target.dispatchEvent(new PointerEvent('pointerover', pointer));
      target.dispatchEvent(new MouseEvent('mouseover', base));
      target.dispatchEvent(new PointerEvent('pointerdown', Object.assign({ buttons: 1 }, pointer)));
      target.dispatchEvent(new MouseEvent('mousedown', Object.assign({ buttons: 1, detail: 1 }, base)));
      if (typeof el.focus === 'function') el.focus({ preventScroll: true });
      target.dispatchEvent(new PointerEvent('pointerup', pointer));
      target.dispatchEvent(new MouseEvent('mouseup', Object.assign({ detail: 1 }, base)));
      target.dispatchEvent(new MouseEvent('click', Object.assign({ detail: 1 }, base)));
      return { clicked: d };
    };
    const field = (o) => {
      let el = o.target ? resolve(o.target) : activeDeep();
      if (el instanceof HTMLLabelElement && el.control) el = el.control;
      if (el && !editable(el) && el.querySelector) el = el.querySelector(FIELDS) || el;
      if (!editable(el)) throw new Error(o.target ? 'That element can\'t take text. Try page_find.' : 'No field is focused. Give ref, selector or field.');
      return el;
    };
    const choose = (el, text) => {
      const q = text.toLowerCase();
      const options = Array.from(el.options);
      const option = options.find((p) => p.value.toLowerCase() === q || clean(p.text).toLowerCase() === q) ||
        options.find((p) => clean(p.text).toLowerCase().includes(q));
      if (!option) throw new Error('No option ' + JSON.stringify(text) + ' in that list.');
      el.value = option.value;
      el.dispatchEvent(new Event('input', { bubbles: true }));
      el.dispatchEvent(new Event('change', { bubbles: true }));
    };
    // Selects what the text replaces: everything, or nothing at the end.
    const place = (el, rich, clear) => {
      if (clear) {
        if (rich) {
          const range = document.createRange();
          range.selectNodeContents(el);
          const s = getSelection();
          s.removeAllRanges();
          s.addRange(range);
        } else { try { el.select(); } catch (e) {} }
      } else if (rich) {
        // Add at the end, not wherever focus left the caret.
        const range = document.createRange();
        range.selectNodeContents(el);
        range.collapse(false);
        const s = getSelection();
        s.removeAllRanges();
        s.addRange(range);
      } else {
        try { el.setSelectionRange(el.value.length, el.value.length); } catch (e) {}
      }
    };
    // Sets the value the way frameworks notice, when editing didn't.
    const fill = (el, rich, expected, text) => {
      if (rich) { el.textContent = expected; }
      else {
        const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, expected);
      }
      el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: text }));
    };
    const submitFrom = (el) => {
      const k = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true };
      const go = el.dispatchEvent(new KeyboardEvent('keydown', k));
      el.dispatchEvent(new KeyboardEvent('keypress', k));
      el.dispatchEvent(new KeyboardEvent('keyup', k));
      if (go && el.form && !(el instanceof HTMLTextAreaElement)) {
        if (el.form.requestSubmit) el.form.requestSubmit(); else el.form.submit();
      }
    };
    const type = (o) => {
      const text = o.text || '';
      if (o.phase === 'finish') {
        // After the Mac's text input: keep what it typed, or set the value if it didn't arrive.
        const pending = K.typing;
        K.typing = null;
        const f = pending && o.target ? resolve(o.target) : null;
        if (!f || pending.el !== f) throw new Error('The field changed while typing. Try again.');
        const rich = f.isContentEditable;
        const trusted = (rich ? f.innerText : f.value) === pending.expected;
        if (!trusted) fill(f, rich, pending.expected, text);
        f.dispatchEvent(new Event('change', { bubbles: true }));
        if (o.submit && trusted) watch(f, ['keydown'], 'Enter');
        return { typed: describe(f), trusted, token: K.token };
      }
      const el = field(o);
      el.scrollIntoView({ block: 'center', behavior: 'instant' });
      el.focus({ preventScroll: true });
      if (el instanceof HTMLSelectElement) {
        choose(el, text);
      } else {
        const rich = el.isContentEditable;
        const read = () => rich ? el.innerText : el.value;
        place(el, rich, o.clear);
        const before = read();
        const expected = o.clear ? text : before + text;
        if (o.phase === 'prepare') {
          // The Mac's text input types next; `finish` checks it.
          K.typing = { el, expected };
          return { ready: true, ref: refOf(el) };
        }
        const ok = text.length ? document.execCommand('insertText', false, text) : (o.clear ? document.execCommand('delete') : true);
        // The page isn't focused, or the field ignores editing commands.
        if (!ok || read() !== expected) fill(el, rich, expected, text);
        el.dispatchEvent(new Event('change', { bubbles: true }));
      }
      if (o.submit) submitFrom(el);
      return { typed: describe(el) };
    };
    const scrollsItself = (n) => {
      const s = getComputedStyle(n);
      return (n.scrollHeight > n.clientHeight + 1 && /(auto|scroll)/.test(s.overflowY)) ||
        (n.scrollWidth > n.clientWidth + 1 && /(auto|scroll)/.test(s.overflowX));
    };
    const scroll = (o) => {
      const page = document.scrollingElement || document.documentElement;
      const el = o.target ? resolve(o.target) : null;
      if (el && !o.direction) {
        el.scrollIntoView({ block: 'center', behavior: 'instant' });
        return { scrolledTo: describe(el), position: { x: Math.round(page.scrollLeft), y: Math.round(page.scrollTop) } };
      }
      let box = page;
      if (el) {
        let n = el;
        while (n && n !== document.body && n !== document.documentElement && !scrollsItself(n)) n = n.parentElement || (n.parentNode instanceof ShadowRoot ? n.parentNode.host : null);
        if (n && n !== document.body && n !== document.documentElement) box = n;
      }
      const h = box === page ? innerHeight : box.clientHeight;
      const w = box === page ? innerWidth : box.clientWidth;
      const across = o.direction === 'left' || o.direction === 'right';
      const step = o.amount || Math.round((across ? w : h) * 0.8);
      // Instant, even on pages with scroll-behavior: smooth, so the position below is where it ends up.
      const by = (left, top) => box.scrollBy({ left, top, behavior: 'instant' });
      const to = (top) => box.scrollTo({ left: box.scrollLeft, top, behavior: 'instant' });
      switch (o.direction) {
        case 'up': by(0, -step); break;
        case 'down': by(0, step); break;
        case 'left': by(-step, 0); break;
        case 'right': by(step, 0); break;
        case 'top': to(0); break;
        case 'bottom': to(box.scrollHeight); break;
      }
      return { position: {
        x: Math.round(box.scrollLeft), y: Math.round(box.scrollTop),
        width: box.scrollWidth, height: box.scrollHeight, viewportWidth: w, viewportHeight: h,
        atBottom: box.scrollTop + h >= box.scrollHeight - 2,
      } };
    };
    // What a person can't see: agents read none of it, since that is where hidden instructions
    // for them tend to be. `concealed` hides an element and all inside it; `unseen` hides an
    // element's own text, which a child may show again (visibility).
    const SKIP = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'HEAD', 'TITLE', 'META', 'LINK', 'IFRAME', 'FRAME', 'OBJECT', 'EMBED', 'CANVAS', 'svg', 'SVG', 'math']);
    const concealed = (el, s) => {
      if (s.display === 'none' || s.contentVisibility === 'hidden' || el.getAttribute('aria-hidden') === 'true') return true;
      if (parseFloat(s.opacity) === 0) return true;
      if (/^rect\(\s*(0(px)?[\s,]*){4}\)$/.test(s.clip)) return true;
      if (/^(inset\(\s*(50|100)%|circle\(\s*0)/.test(s.clipPath)) return true;
      if (s.display === 'contents') return false;
      const r = el.getBoundingClientRect();
      const clips = s.overflow === 'hidden' || s.overflowX === 'hidden' || s.overflowY === 'hidden' || s.overflow === 'clip';
      if (clips && (r.width <= 1 || r.height <= 1)) return true;
      if (s.position === 'absolute' || s.position === 'fixed') {
        const sx = s.position === 'fixed' ? 0 : scrollX, sy = s.position === 'fixed' ? 0 : scrollY;
        if (r.right + sx <= 0 || r.bottom + sy <= 0) return true;
      }
      return clips && parseFloat(s.textIndent) <= -999;
    };
    const unseen = (s) => s.visibility !== 'visible' || parseFloat(s.fontSize) < 2 || s.color === 'transparent' || /^rgba\(.*,\s*0\)$/.test(s.color);
    const BLOCKS = new Set(['block', 'flex', 'grid', 'list-item', 'table', 'table-row', 'table-caption', 'flow-root']);
    const isBlock = (s) => BLOCKS.has(s.display.split(' ').pop());
    // An element's children as shown: an open shadow root's instead of its own, slots filled in.
    const shown = (el) => {
      if (el instanceof HTMLSlotElement) {
        const assigned = el.assignedNodes({ flatten: true });
        return assigned.length ? assigned : Array.from(el.childNodes);
      }
      // A closed <details> shows only its summary.
      if (el instanceof HTMLDetailsElement && !el.open) return Array.from(el.children).filter((c) => c.tagName === 'SUMMARY');
      return Array.from((el.shadowRoot || el).childNodes);
    };
    // The visible text inside root, like innerText without what is hidden. Stops at `limit`.
    const textIn = (root, limit) => {
      const out = [];
      let size = 0;
      const add = (t) => { out.push(t); size += t.length; };
      const walk = (el, s) => {
        for (const n of shown(el)) {
          if (size > limit) return;
          if (n.nodeType === 3) {
            if (unseen(s)) continue;
            const t = /^pre/.test(s.whiteSpace) ? n.data : n.data.replace(/\s+/g, ' ');
            if (t) add(t);
          } else if (n.nodeType === 1 && !SKIP.has(n.tagName)) {
            if (n.tagName === 'BR') { add('\n'); continue; }
            const ns = getComputedStyle(n);
            if (concealed(n, ns)) continue;
            const block = isBlock(ns);
            if (block) add('\n');
            if (n instanceof HTMLInputElement && ['submit', 'button'].includes(n.type)) add(' ' + n.value + ' ');
            if (n instanceof HTMLSelectElement) { const o = n.selectedOptions[0]; if (o) add(' ' + o.text + ' '); }
            else walk(n, ns);
            if (ns.display === 'table-cell') add('\t');
            if (block) add('\n');
          }
        }
      };
      if (root) walk(root, getComputedStyle(root));
      return out.join('').replace(/[ \t]*\n[ \t]*/g, '\n').replace(/[ \t]{2,}/g, ' ').replace(/\n{3,}/g, '\n\n').trim().slice(0, limit);
    };
    // An outline of the frame for agents: landmarks, headings, text and, with refs for page_click
    // and page_type, what can be clicked or filled in. One line per thing, indented by depth.
    const LANDMARKS = { NAV: 'navigation', MAIN: 'main', ASIDE: 'complementary', FORM: 'form', DIALOG: 'dialog', UL: 'list', OL: 'list', TABLE: 'table', HEADER: 'banner', FOOTER: 'contentinfo' };
    const roleOf = (el) => {
      const role = el.getAttribute('role');
      if (role) return role;
      const tag = el.tagName;
      if (/^H[1-6]$/.test(tag)) return 'heading';
      if (tag === 'A') return el.hasAttribute('href') ? 'link' : '';
      if (tag === 'BUTTON' || tag === 'SUMMARY') return 'button';
      if (tag === 'SELECT') return 'combobox';
      if (tag === 'TEXTAREA') return 'textbox';
      if (tag === 'IMG') return 'img';
      if (tag === 'LI') return 'listitem';
      if (tag === 'TR') return 'row';
      if (tag === 'SECTION' && (el.getAttribute('aria-label') || el.getAttribute('aria-labelledby'))) return 'region';
      if (el instanceof HTMLInputElement) {
        const t = el.type;
        if (['checkbox', 'radio'].includes(t)) return t;
        if (['submit', 'button', 'reset', 'image'].includes(t)) return 'button';
        if (t === 'range') return 'slider';
        if (t === 'search') return 'searchbox';
        if (t === 'file') return 'button';
        return 'textbox';
      }
      return LANDMARKS[tag] || '';
    };
    const quote = (t) => JSON.stringify(t);
    const snapshot = (limit) => {
      const lines = [];
      let size = 0;
      const line = (depth, t) => { lines.push('  '.repeat(depth) + '- ' + t); size += t.length + depth * 2 + 3; };
      let pending = '';
      let pendingDepth = 0;
      const flush = () => {
        const t = clean(pending, 300);
        if (t) line(pendingDepth, 'text: ' + t);
        pending = '';
      };
      const control = (el, role, depth) => {
        let t = role;
        const name = clean(labelOf(el)) || (el instanceof HTMLSelectElement ? '' : clean(textIn(el, 300), 300));
        if (name) t += ' ' + quote(name);
        if (role === 'heading') t += ' [level=' + (/^H[1-6]$/.test(el.tagName) ? el.tagName[1] : (el.getAttribute('aria-level') || 2)) + ']';
        if (role === 'img') return name ? line(depth, t) : undefined;
        if (el.matches(INTERACTIVE) || el.getAttribute('role')) t += ' [ref=' + refOf(el) + ']';
        if (el instanceof HTMLInputElement && (el.type === 'checkbox' || el.type === 'radio') && el.checked) t += ' [checked]';
        if (el.getAttribute('aria-checked') === 'true' || el.getAttribute('aria-selected') === 'true') t += ' [selected]';
        if (el.getAttribute('aria-expanded')) t += ' [expanded=' + el.getAttribute('aria-expanded') + ']';
        if (el.disabled) t += ' [disabled]';
        if (el instanceof HTMLSelectElement) {
          const o = el.selectedOptions && el.selectedOptions[0];
          if (o) t += ': ' + quote(clean(o.text));
        } else if ((el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement) && (role === 'textbox' || role === 'searchbox')) {
          const v = valueOf(el);
          if (v) t += ': ' + quote(clean(v, 200));
        }
        if (el instanceof HTMLAnchorElement && el.href && !el.href.startsWith('javascript:')) t += ' [url=' + clean(el.href, 200) + ']';
        line(depth, t);
      };
      const walk = (el, s, depth) => {
        for (const n of shown(el)) {
          if (size > limit) return;
          if (n.nodeType === 3) {
            if (!unseen(s)) { if (!pending) pendingDepth = depth; pending += n.data; }
            continue;
          }
          if (n.nodeType !== 1 || SKIP.has(n.tagName)) continue;
          const ns = getComputedStyle(n);
          if (concealed(n, ns)) continue;
          const role = roleOf(n);
          const leaf = ['heading', 'link', 'button', 'textbox', 'searchbox', 'combobox', 'checkbox', 'radio', 'switch', 'slider', 'tab', 'menuitem', 'option', 'img'].includes(role) ||
            (n.matches(INTERACTIVE) && !n.querySelector(INTERACTIVE));
          if (leaf) {
            flush();
            control(n, role || 'generic', depth);
            continue;
          }
          const block = isBlock(ns);
          if (block) flush();
          if (['navigation', 'main', 'complementary', 'form', 'dialog', 'list', 'table', 'region', 'banner', 'contentinfo', 'search', 'tablist', 'menu', 'listbox', 'radiogroup', 'grid', 'tree'].includes(role)) {
            const name = clean(n.getAttribute('aria-label') || '');
            line(depth, role + (name ? ' ' + quote(name) : '') + ':');
            walk(n, ns, depth + 1);
            flush();
          } else if ((role === 'listitem' || role === 'row') && !n.querySelector(INTERACTIVE)) {
            const t = role === 'row'
              ? Array.from(n.children).map((c) => clean(textIn(c, 300), 300)).filter(Boolean).join(' | ')
              : textIn(n, 300);
            if (t) line(depth, role + ': ' + clean(t, 300));
          } else if (role === 'listitem' || role === 'row') {
            line(depth, role + ':');
            walk(n, ns, depth + 1);
            flush();
          } else {
            walk(n, ns, depth);
            if (block) flush();
          }
        }
      };
      if (document.body) { walk(document.body, getComputedStyle(document.body), 0); flush(); }
      return lines.join('\n').slice(0, limit);
    };
    // Focusable elements in page order, for Tab.
    const FOCUSABLE = 'a[href], button:not([disabled]), input:not([type="hidden"]):not([disabled]), select:not([disabled]), textarea:not([disabled]), summary, iframe, [contenteditable=""], [contenteditable="true"], [tabindex]:not([tabindex="-1"])';
    // What a key does when the page doesn't stop it. Events made in the page don't do it by themselves.
    // Sets a field's value the way frameworks notice, and puts the caret at `caret`.
    const setValue = (el, value, caret, inputType, data) => {
      const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
      Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, value);
      try { el.setSelectionRange(caret, caret); } catch (e) {}
      el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType, data }));
    };
    const keyDefault = (el, k) => {
      const field = editable(el) && !(el instanceof HTMLSelectElement);
      const rich = !!el && el.isContentEditable;
      if (k.command && k.key.toLowerCase() === 'a') {
        if (field && !rich) { try { el.select(); } catch (e) {} } else { getSelection().selectAllChildren(rich ? el : document.body); }
        return 'selected all';
      }
      if (k.command || k.control || k.option) return null;
      if (k.key.length === 1 && field) {
        const before = rich ? null : el.value;
        // The page isn't focused, or the field ignores editing commands: edit the value.
        if ((!document.execCommand('insertText', false, k.key) || el.value === before) && !rich) {
          const at = el.selectionStart ?? el.value.length, end = el.selectionEnd ?? at;
          setValue(el, el.value.slice(0, at) + k.key + el.value.slice(end), at + 1, 'insertText', k.key);
        }
        return 'typed';
      }
      switch (k.key) {
        case 'Enter':
          if (el instanceof HTMLTextAreaElement || rich) { document.execCommand(rich ? 'insertParagraph' : 'insertLineBreak'); return 'new line'; }
          if (el instanceof HTMLInputElement && el.form) { if (el.form.requestSubmit) el.form.requestSubmit(); else el.form.submit(); return 'submitted'; }
          if (el instanceof HTMLAnchorElement || el instanceof HTMLButtonElement || (el && el.getAttribute && el.getAttribute('role') === 'button')) { el.click(); return 'clicked'; }
          return null;
        case ' ':
          if (el instanceof HTMLButtonElement || (el instanceof HTMLInputElement && ['checkbox', 'radio', 'button', 'submit'].includes(el.type)) ||
              (el && el.getAttribute && ['button', 'checkbox', 'switch'].includes(el.getAttribute('role')))) { el.click(); return 'clicked'; }
          return null;
        case 'Tab': {
          const all = queryAll(FOCUSABLE).filter(isVisible);
          if (!all.length) return null;
          const i = all.indexOf(el);
          const n = k.shift ? (i <= 0 ? all.length - 1 : i - 1) : (i < 0 || i === all.length - 1 ? 0 : i + 1);
          const next = all[n];
          next.focus({ preventScroll: true });
          return 'focused ' + refOf(next);
        }
        case 'Backspace': case 'Delete':
          if (!field) return null;
          const before = rich ? null : el.value;
          if ((!document.execCommand(k.key === 'Delete' ? 'forwardDelete' : 'delete') || el.value === before) && !rich) {
            let at = el.selectionStart ?? el.value.length, end = el.selectionEnd ?? at;
            if (at === end) { if (k.key === 'Delete') end = Math.min(el.value.length, end + 1); else at = Math.max(0, at - 1); }
            setValue(el, el.value.slice(0, at) + el.value.slice(end), at, k.key === 'Delete' ? 'deleteContentForward' : 'deleteContentBackward', null);
          }
          return 'deleted';
        case 'ArrowUp': case 'ArrowDown':
          if (el instanceof HTMLSelectElement) {
            const i = Math.max(0, Math.min(el.options.length - 1, el.selectedIndex + (k.key === 'ArrowDown' ? 1 : -1)));
            if (i !== el.selectedIndex) { el.selectedIndex = i; el.dispatchEvent(new Event('input', { bubbles: true })); el.dispatchEvent(new Event('change', { bubbles: true })); }
            return 'chose ' + clean(el.options[i] ? el.options[i].text : '');
          }
          // Falls through: scroll the page.
        case 'PageUp': case 'PageDown': case 'Home': case 'End': {
          if (field) return null;
          const page = document.scrollingElement || document.documentElement;
          const step = { ArrowUp: -40, ArrowDown: 40, PageUp: -innerHeight * 0.8, PageDown: innerHeight * 0.8 }[k.key];
          if (step) page.scrollBy({ top: step, behavior: 'instant' });
          else page.scrollTo({ top: k.key === 'Home' ? 0 : page.scrollHeight, behavior: 'instant' });
          return 'scrolled';
        }
        default: return null;
      }
    };
    const pressKey = (o) => {
      let el = o.target ? resolve(o.target) : activeDeep();
      if (el instanceof HTMLLabelElement && el.control) el = el.control;
      if (o.target && typeof el.focus === 'function') { el.scrollIntoView({ block: 'center', behavior: 'instant' }); el.focus({ preventScroll: true }); }
      if (!el || el === document.documentElement) el = document.body;
      const k = o.key;
      const init = { key: k.key, code: k.code, keyCode: k.keyCode, which: k.keyCode, shiftKey: k.shift, ctrlKey: k.control, altKey: k.option, metaKey: k.command,
        bubbles: true, cancelable: true, composed: true, view: window };
      const go = el.dispatchEvent(new KeyboardEvent('keydown', init));
      let did = null;
      if (go) {
        const printable = k.key.length === 1 || k.key === 'Enter';
        const keep = !printable || k.command || k.control || el.dispatchEvent(new KeyboardEvent('keypress', Object.assign({}, init, { charCode: k.key === 'Enter' ? 13 : k.key.charCodeAt(0) })));
        if (keep) did = keyDefault(el, k);
      }
      el.dispatchEvent(new KeyboardEvent('keyup', init));
      const out = { pressed: k.key === ' ' ? 'Space' : k.key, prevented: !go, target: el === document.body ? null : describe(el) };
      if (did) out.did = did;
      return out;
    };
    // Which form an action would send and its fields, for `sends`. Names and types only, never values.
    const SUBMITS = 'button:not([type]), button[type="submit"], input[type="submit"], input[type="image"]';
    const sends = (o) => {
      const none = { fields: [] };
      let el = o.target ? resolve(o.target) : activeDeep();
      if (el instanceof HTMLLabelElement && el.control) el = el.control;
      if (!el || !el.closest) return none;
      const textField = (el instanceof HTMLInputElement && editable(el));
      let form = null, scope = null;
      if (textField && (o.via === 'type' || (o.via === 'press' && o.key && o.key.key === 'Enter'))) {
        // Return in a field sends its form; a field without one counts on its own.
        form = el.form;
        scope = form ? null : [el];
      } else if (o.via === 'click' || o.via === 'press') {
        const c = el.closest('button, input, [role="button"], a') || el;
        form = c.form || c.closest('form');
        if (!form) return none;
        // A submit button sends its form; on a form without one, any button may (scripts send it).
        const hasSubmit = Array.from(form.elements).some((f) => f.matches(SUBMITS));
        const buttonLike = c.matches('button, input[type="button"], [role="button"], a');
        if (!c.matches(SUBMITS) && (hasSubmit || !buttonLike)) return none;
      } else if (o.via === 'type' && el.form && !(el instanceof HTMLTextAreaElement)) {
        form = el.form;
      }
      const list = scope || (form ? Array.from(form.elements) : []);
      const fields = list.filter((f) => f instanceof HTMLInputElement || f instanceof HTMLSelectElement).slice(0, 200).map((f) => ({
        type: String(f.type || '').toLowerCase(), autocomplete: f.getAttribute('autocomplete') || '',
        name: f.getAttribute('name') || '', id: f.id || '' }));
      return { fields, site: location.hostname };
    };
    // When the document last changed, watched from the first time an agent asks.
    const quiet = () => {
      if (!K.changes) {
        K.lastChange = Date.now();
        K.changes = new MutationObserver(() => { K.lastChange = Date.now(); });
        K.changes.observe(document, { subtree: true, childList: true, characterData: true });
      }
      return { ready: document.readyState === 'complete', quietFor: Date.now() - K.lastChange };
    };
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
