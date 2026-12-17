// Koru: link hints. Puts letters on every link and button in view; typing them clicks it.
// Runs in Koru's own content world, so the page can't see the hints or fake an answer.
// `__koruLinkHints.show(labelSets, newTab)` resolves with a JSON string:
// {"result": "clicked" | "open" | "cancelled" | "nothing", "url"?: "..."}.
(() => {
  if (globalThis.__koruLinkHints) return;

  const CLICKABLE = [
    'a[href]', 'area[href]', 'button', 'input:not([type=hidden])', 'select', 'textarea', 'summary', 'label[for]',
    '[role=button]', '[role=link]', '[role=checkbox]', '[role=radio]', '[role=tab]', '[role=menuitem]', '[role=option]',
    '[role=switch]', '[contenteditable=""]', '[contenteditable=true]', '[onclick]', '[tabindex]:not([tabindex="-1"])',
  ].join(',');

  let session = null;

  // Fields you type in get the focus; everything else, image and file inputs too, gets a click.
  const TEXT_INPUTS = ['text', 'search', 'email', 'url', 'tel', 'password', 'number', ''];
  const isTyping = (el) => (el.tagName === 'INPUT' && TEXT_INPUTS.includes((el.getAttribute('type') || '').toLowerCase()))
    || el.matches('textarea, select, [contenteditable=""], [contenteditable=true]');
  // Only a link swallows what's inside it: a clickable box ([onclick], [tabindex]…) doesn't.
  const LINK = 'a[href], area[href], [role=link]';

  // Visible, in the viewport, enabled and not covered by something else at its center.
  const visibleRect = (el) => {
    if (el.disabled) return null;
    if (el.checkVisibility && !el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return null;
    for (const rect of el.getClientRects()) {
      if (rect.width < 3 || rect.height < 3) continue;
      if (rect.bottom <= 0 || rect.right <= 0 || rect.top >= innerHeight || rect.left >= innerWidth) continue;
      const x = Math.min(Math.max(rect.left + 2, 0), innerWidth - 1);
      const y = Math.min(Math.max(rect.top + rect.height / 2, 0), innerHeight - 1);
      const root = el.getRootNode();
      const top = (root.elementFromPoint ? root : document).elementFromPoint(x, y);
      if (top && (top === el || el.contains(top) || top.contains(el))) return rect;
    }
    return null;
  };

  // The document and every open shadow root in it, so web components' buttons count too.
  const roots = () => {
    const all = [document];
    for (let i = 0; i < all.length; i++) {
      for (const el of all[i].querySelectorAll('*')) if (el.shadowRoot) all.push(el.shadowRoot);
    }
    return all;
  };

  const targets = (max) => {
    const found = [];
    const seen = new Set();
    for (const root of roots()) {
      for (const el of root.querySelectorAll(CLICKABLE)) {
        if (found.length >= max) return found;
        // Something clickable inside a link gets no hint of its own: the link has one.
        if (seen.has(el)) continue;
        const rect = visibleRect(el);
        if (!rect) continue;
        if (el.matches(LINK)) el.querySelectorAll(CLICKABLE).forEach((inner) => seen.add(inner));
        found.push({ el, rect });
      }
    }
    return found;
  };

  const finish = (answer) => {
    if (!session) return;
    const { resolve, host } = session;
    session = null;
    host.remove();
    removeEventListener('scroll', onScroll, true);
    removeEventListener('mousedown', cancel, true);
    removeEventListener('resize', cancel, true);
    resolve(JSON.stringify(answer));
  };

  const cancel = () => finish({ result: 'cancelled' });
  // Only the page scrolling moves the labels off their targets; a carousel scrolling doesn't.
  const onScroll = (event) => { if (event.target === document || event.target === document.scrollingElement) cancel(); };

  const activate = (el) => {
    const link = el.closest('a[href], area[href]');
    if (session.newTab && link && /^https?:/i.test(link.href)) return finish({ result: 'open', url: link.href });
    finish({ result: 'clicked' });
    el.focus({ preventScroll: true });
    if (isTyping(el)) return;
    el.click();
  };

  const render = () => {
    for (const hint of session.hints) {
      const matches = hint.label.startsWith(session.typed);
      hint.node.hidden = !matches;
      hint.node.firstChild.textContent = hint.label.slice(0, session.typed.length);
      hint.node.lastChild.textContent = hint.label.slice(session.typed.length);
    }
  };

  function onKey(event) {
    if (!session || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    if (event.key === 'Escape') return cancel();
    if (event.key === 'Backspace') {
      session.typed = session.typed.slice(0, -1);
      return render();
    }
    const key = event.key.length === 1 ? event.key.toLowerCase() : '';
    if (!key) return;
    const typed = session.typed + key;
    const left = session.hints.filter((hint) => hint.label.startsWith(typed));
    if (left.length === 0) return;
    session.typed = typed;
    const exact = left.find((hint) => hint.label === typed);
    if (exact) return activate(exact.el);
    render();
  }

  const show = (labelSets, newTab) => new Promise((resolve) => {
    if (session) finish({ result: 'cancelled' });
    const max = labelSets['2'].length;
    const found = targets(max);
    if (found.length === 0) return resolve(JSON.stringify({ result: 'nothing' }));
    const labels = found.length <= labelSets['1'].length ? labelSets['1'] : labelSets['2'];

    const host = document.createElement('koru-link-hints');
    host.style.cssText = 'all: initial; position: fixed; inset: 0; z-index: 2147483647; pointer-events: none;';
    const root = host.attachShadow({ mode: 'closed' });
    const style = document.createElement('style');
    style.textContent = `
      .hint { position: fixed; padding: 1px 4px; border-radius: 4px; font: 700 11px/1.3 ui-monospace, Menlo, monospace;
              letter-spacing: 0.04em; text-transform: uppercase; color: #1d1d1f; background: #ffd60a;
              border: 1px solid rgba(0, 0, 0, 0.25); box-shadow: 0 1px 3px rgba(0, 0, 0, 0.3); white-space: nowrap; }
      .typed { opacity: 0.4; }`;
    root.append(style);
    const hints = found.map(({ el, rect }, index) => {
      const node = document.createElement('span');
      node.className = 'hint';
      node.style.left = Math.max(rect.left - 2, 0) + 'px';
      node.style.top = Math.max(rect.top - 2, 0) + 'px';
      const typed = document.createElement('span');
      typed.className = 'typed';
      node.append(typed, document.createElement('span'));
      root.append(node);
      return { el, node, label: labels[index] };
    });
    document.documentElement.append(host);
    session = { resolve, host, hints, typed: '', newTab: !!newTab };
    render();
    addEventListener('scroll', onScroll, true);
    addEventListener('mousedown', cancel, true);
    addEventListener('resize', cancel, true);
  });

  // Listening from the start, not from show(), puts this ahead of the page's own key listeners
  // that come later, so typing a label doesn't also run the page's shortcuts. Idle until show().
  addEventListener('keydown', onKey, true);
  globalThis.__koruLinkHints = { show, cancel };
})();
