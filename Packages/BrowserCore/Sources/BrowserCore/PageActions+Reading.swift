extension PageAction {
    /// Part of `script`: the page's visible text and an outline with refs, without what a person can't see.
    static let readingScript = #"""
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
    """#
}
