extension PageAction {
    /// Part of `script`: the agent's state, finding elements and refs, and the frames of the page.
    static let findScript = #"""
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
    """#
}
