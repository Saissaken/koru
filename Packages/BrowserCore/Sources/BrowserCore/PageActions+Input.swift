extension PageAction {
    /// Part of `script`: clicks, typing and scrolling.
    static let inputScript = #"""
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
    """#

    /// Part of `script`: keys, and the form a field would send.
    static let keysScript = #"""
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
    // The frames in a part of the page: hosted card fields are the payment provider's frames (AGT4-2).
    const framesIn = (root) => Array.from(root.querySelectorAll('iframe')).slice(0, 50).map((f) => {
      let host = '';
      try { host = new URL(f.getAttribute('src') || '', location.href).hostname; } catch (e) {}
      return { host, name: f.getAttribute('name') || '', title: f.getAttribute('title') || '' };
    });
    // A click outside any form: the nearest box around it with fields or frames, which a page
    // script sends (a checkout or a sign-in built without a form).
    const boxAround = (c) => {
      let n = c.parentElement;
      for (let i = 0; n && n !== document.documentElement && i < 8; i += 1, n = n.parentElement) {
        if (n.querySelector('input, select, iframe')) return n;
      }
      return null;
    };
    // What a click outside a form can't send: a field, a choice, or a link that goes elsewhere.
    const sendsNothing = (c) => editable(c) || c instanceof HTMLLabelElement || c.matches('input[type="checkbox"], input[type="radio"]') ||
      (c instanceof HTMLAnchorElement && c.hasAttribute('href') && !/^(#|javascript:)/i.test(c.getAttribute('href').trim()));
    const sends = (o) => {
      const none = { fields: [] };
      let el = o.target ? resolve(o.target) : activeDeep();
      if (el instanceof HTMLLabelElement && el.control) el = el.control;
      if (!el || !el.closest) return none;
      const textField = (el instanceof HTMLInputElement && editable(el));
      let form = null, scope = null, box = null;
      if (textField && (o.via === 'type' || (o.via === 'press' && o.key && o.key.key === 'Enter'))) {
        // Return in a field sends its form; a field without one counts with the box around it.
        form = el.form;
        box = form ? null : boxAround(el);
        scope = form ? null : (box ? Array.from(box.querySelectorAll('input, select')) : [el]);
      } else if (o.via === 'click' || o.via === 'press') {
        const c = el.closest('button, input, [role="button"], a') || el;
        form = c.form || c.closest('form');
        if (form) {
          // A submit button sends its form; on a form without one, any button may (scripts send it).
          const hasSubmit = Array.from(form.elements).some((f) => f.matches(SUBMITS));
          const buttonLike = c.matches('button, input[type="button"], [role="button"], a');
          if (!c.matches(SUBMITS) && (hasSubmit || !buttonLike)) return none;
        } else {
          if (sendsNothing(c)) return none;
          box = boxAround(c);
          if (!box) return none;
          scope = Array.from(box.querySelectorAll('input, select'));
        }
      } else if (o.via === 'type' && el.form && !(el instanceof HTMLTextAreaElement)) {
        form = el.form;
      }
      const list = scope || (form ? Array.from(form.elements) : []);
      const fields = list.filter((f) => f instanceof HTMLInputElement || f instanceof HTMLSelectElement).slice(0, 200).map((f) => ({
        type: String(f.type || '').toLowerCase(), autocomplete: f.getAttribute('autocomplete') || '',
        name: f.getAttribute('name') || '', id: f.id || '' }));
      const frames = form ? framesIn(form) : box ? framesIn(box) : [];
      return { fields, frames, site: location.hostname };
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
    """#
}
