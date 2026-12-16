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

/// What agents do inside a page: find elements, click, type and scroll. Pure, so the arguments and
/// the script are checked on Linux. WebEngine runs `PageAction.script` in its own script world,
/// where the page can't see or change it, with `input` as its one argument.
public enum PageAction: Hashable, Sendable {
    case find(match: String?, selector: String?, limit: Int)
    case click(PageTarget)
    case type(text: String, target: PageTarget?, clear: Bool, submit: Bool)
    case scroll(direction: ScrollDirection?, amount: Int?, target: PageTarget?)

    public static let defaultFindLimit = 30
    public static let maxFindLimit = 200

    /// Reads `page.find`, `page.click`, `page.type` or `page.scroll`. Nil for any other command.
    public init?(_ invocation: CommandInvocation) throws {
        switch invocation.id {
        case .pageFind:
            let limit = invocation.integer("limit") ?? Self.defaultFindLimit
            guard (1...Self.maxFindLimit).contains(limit) else { throw CommandError.invalidValue("limit (1 to \(Self.maxFindLimit))", String(limit)) }
            let target = PageTarget(selector: invocation.string("selector"), match: invocation.string("text"))
            self = .find(match: target.match, selector: target.selector, limit: limit)
        case .pageClick:
            let target = PageTarget(ref: invocation.string("ref"), selector: invocation.string("selector"), match: invocation.string("text"))
            guard !target.isEmpty else { throw CommandError.missingArgument("ref, selector or text") }
            self = .click(target)
        case .pageType:
            let target = PageTarget(ref: invocation.string("ref"), selector: invocation.string("selector"), match: invocation.string("field"), editable: true)
            self = .type(
                text: invocation.string("text") ?? "",
                target: target.isEmpty ? nil : target,
                clear: invocation.boolean("clear") ?? true,
                submit: invocation.boolean("submit") ?? false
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
            let target = PageTarget(ref: invocation.string("ref"), selector: invocation.string("selector"))
            // Without an element, scrolling means scrolling the page down.
            self = .scroll(direction: direction ?? (target.isEmpty ? .down : nil), amount: amount, target: target.isEmpty ? nil : target)
        default:
            return nil
        }
    }

    /// Whether the page may navigate afterwards, so the caller waits for it to settle.
    public var mayNavigate: Bool {
        switch self {
        case .click: true
        case .type(_, _, _, let submit): submit
        case .find, .scroll: false
        }
    }

    /// The script's one argument, as JSON.
    public var input: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: (try? encoder.encode(Input(self))) ?? Data("{}".utf8), as: UTF8.self)
    }

    /// Reads what the script answered: the details as JSON, or the reason it couldn't.
    public static func result(from raw: String) throws -> JSONValue {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8)), case .object(var object) = value else {
            throw CommandError.unavailable("The page didn't answer. It may still be loading; try again.")
        }
        guard object["ok"] == .bool(true) else {
            throw CommandError.unavailable(object["error"]?.stringValue ?? "The page refused.")
        }
        object["ok"] = nil
        return .object(object)
    }

    private struct Input: Encodable {
        var action: String
        var match: String?
        var selector: String?
        var limit: Int?
        var target: PageTarget?
        var text: String?
        var clear: Bool?
        var submit: Bool?
        var direction: ScrollDirection?
        var amount: Int?

        init(_ action: PageAction) {
            switch action {
            case .find(let match, let selector, let limit):
                self.action = "find"
                self.match = match
                self.selector = selector
                self.limit = limit
            case .click(let target):
                self.action = "click"
                self.target = target
            case .type(let text, let target, let clear, let submit):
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
    const K = globalThis.__koruAgent || (globalThis.__koruAgent = { refs: new Map(), ids: new WeakMap(), next: 1 });
    const INTERACTIVE = 'a[href], button, input:not([type="hidden"]), select, textarea, summary, label[for], [role="button"], [role="link"], [role="checkbox"], [role="radio"], [role="switch"], [role="tab"], [role="menuitem"], [role="option"], [role="combobox"], [role="textbox"], [role="searchbox"], [contenteditable=""], [contenteditable="true"], [onclick], [tabindex]:not([tabindex="-1"])';
    const FIELDS = 'input:not([type="hidden"]), textarea, select, [contenteditable=""], [contenteditable="true"]';
    const clean = (s, n) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, n || 120);
    const refOf = (el) => {
      let r = K.ids.get(el);
      if (!r) { r = 'e' + K.next++; K.ids.set(el, r); K.refs.set(r, new WeakRef(el)); }
      return r;
    };
    const isVisible = (el) => {
      if (!el.isConnected) return false;
      // Safari 17.4+ and Chromium; the older option names cover Chromium 105-120.
      if (el.checkVisibility && !el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true, opacityProperty: true, visibilityProperty: true })) return false;
      if (getComputedStyle(el).visibility !== 'visible') return false;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    };
    const onScreen = (el) => { const r = el.getBoundingClientRect(); return r.bottom > 0 && r.right > 0 && r.top < innerHeight && r.left < innerWidth; };
    const isSecret = (el) => el instanceof HTMLInputElement && el.type === 'password';
    const editable = (el) => !!el && (el.isContentEditable || el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement ||
      (el instanceof HTMLInputElement && !['button', 'submit', 'reset', 'checkbox', 'radio', 'file', 'image', 'hidden', 'range', 'color'].includes(el.type)));
    const labelOf = (el) => {
      const aria = el.getAttribute('aria-label');
      if (aria) return aria;
      const by = el.getAttribute('aria-labelledby');
      if (by) {
        const t = by.split(/\s+/).map((id) => document.getElementById(id)).filter(Boolean).map((n) => n.innerText).join(' ');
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
        try { pool = Array.from(document.querySelectorAll(o.selector)); }
        catch (e) { throw new Error('Not a valid CSS selector: ' + o.selector); }
      } else {
        pool = Array.from(document.querySelectorAll(o.editable ? FIELDS : INTERACTIVE));
      }
      pool = pool.filter(isVisible);
      if (o.match) {
        const q = clean(o.match, 500).toLowerCase();
        let found = pool.filter((el) => haystack(el).includes(q));
        if (!found.length && !o.selector && !o.editable && document.body) {
          // Words outside buttons and links: the innermost visible element that shows them.
          found = Array.from(document.body.querySelectorAll('*')).filter((el) =>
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
    // No requestAnimationFrame: it never fires in a tab that isn't on screen.
    const settle = () => new Promise((done) => setTimeout(done, 0));
    const click = async (t) => {
      const el = resolve(t);
      el.scrollIntoView({ block: 'center', inline: 'center', behavior: 'instant' });
      await settle();
      const d = describe(el);
      const r = el.getBoundingClientRect();
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const top = document.elementFromPoint(x, y);
      const target = top && (top === el || el.contains(top)) ? top : el;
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
    const type = (o) => {
      let el = o.target ? resolve(o.target) : document.activeElement;
      if (el instanceof HTMLLabelElement && el.control) el = el.control;
      if (el && !editable(el) && el.querySelector) el = el.querySelector(FIELDS) || el;
      if (!editable(el)) throw new Error(o.target ? 'That element can\'t take text. Try page_find.' : 'No field is focused. Give ref, selector or field.');
      el.scrollIntoView({ block: 'center', behavior: 'instant' });
      el.focus({ preventScroll: true });
      const text = o.text || '';
      if (el instanceof HTMLSelectElement) {
        const q = text.toLowerCase();
        const options = Array.from(el.options);
        const option = options.find((p) => p.value.toLowerCase() === q || clean(p.text).toLowerCase() === q) ||
          options.find((p) => clean(p.text).toLowerCase().includes(q));
        if (!option) throw new Error('No option ' + JSON.stringify(text) + ' in that list.');
        el.value = option.value;
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      } else {
        const rich = el.isContentEditable;
        const read = () => rich ? el.innerText : el.value;
        if (o.clear) {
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
        const before = read();
        const ok = text.length ? document.execCommand('insertText', false, text) : (o.clear ? document.execCommand('delete') : true);
        const expected = o.clear ? text : before + text;
        if (!ok || read() !== expected) {
          // The page isn't focused, or the field ignores editing commands: set the value the way frameworks notice.
          if (rich) { el.textContent = expected; }
          else {
            const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, expected);
          }
          el.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: text }));
        }
        el.dispatchEvent(new Event('change', { bubbles: true }));
      }
      if (o.submit) {
        const k = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true };
        const go = el.dispatchEvent(new KeyboardEvent('keydown', k));
        el.dispatchEvent(new KeyboardEvent('keypress', k));
        el.dispatchEvent(new KeyboardEvent('keyup', k));
        if (go && el.form && !(el instanceof HTMLTextAreaElement)) {
          if (el.form.requestSubmit) el.form.requestSubmit(); else el.form.submit();
        }
      }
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
        while (n && n !== document.body && n !== document.documentElement && !scrollsItself(n)) n = n.parentElement;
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
    try {
      const o = JSON.parse(input);
      let out;
      switch (o.action) {
        case 'find': {
          const all = search(o);
          out = { count: all.length, elements: all.slice(0, o.limit).map(describe) };
          break;
        }
        case 'click': out = await click(o.target); break;
        case 'type': out = type(o); break;
        case 'scroll': out = scroll(o); break;
        default: throw new Error('Unknown action ' + o.action);
      }
      out.ok = true;
      return JSON.stringify(out);
    } catch (e) {
      return JSON.stringify({ ok: false, error: String((e && e.message) || e) });
    }
    """#
}
