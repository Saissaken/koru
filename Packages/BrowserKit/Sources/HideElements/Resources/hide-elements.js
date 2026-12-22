// Koru: hides the elements a person picked on a site, and runs the picker.
// Runs in Koru's own content world, after `var koruHiddenElements = {site: [selectors]}`.
// The page can't see this world, so it can't read or change the list.
(() => {
  const STYLE_ID = 'koru-hidden-elements';
  const hidden = koruHiddenElements;

  const siteOf = () => {
    if (location.protocol !== 'http:' && location.protocol !== 'https:') return null;
    let host = location.hostname.toLowerCase();
    if (host.startsWith('[') && host.endsWith(']')) host = host.slice(1, -1);
    if (!host) return null;
    return location.port ? host + ':' + location.port : host;
  };
  const site = siteOf();
  let style = null;

  const css = () => (hidden[site] || []).map((s) => s + ' { display: none !important; }').join('\n');

  // One rule per selector. Koru only keeps selectors that can't run into the next rule
  // (HiddenElements.validated), so one the page's CSS engine rejects only drops itself.
  const apply = () => {
    const text = css();
    if (!text) {
      style?.remove();
      style = null;
      return;
    }
    if (!style) {
      style = document.createElement('style');
      style.id = STYLE_ID;
    }
    if (style.textContent !== text) style.textContent = text;
    const parent = document.head || document.documentElement;
    if (parent && style.parentNode !== parent) parent.appendChild(style);
  };

  // A page that rebuilds its head takes the style with it: put it back when the page is ready.
  document.addEventListener('DOMContentLoaded', apply, { once: true });
  window.addEventListener('load', apply, { once: true });
  if (site) apply();

  // MARK: The picker

  const SIMPLE = /^[A-Za-z_][A-Za-z0-9_-]*$/;
  // Ids and classes with long numbers or state words change between visits.
  const unstable = (name) => /\d{4,}/.test(name) || /^(is-|has-)?(active|hover|focus|focused|open|opened|visible|show|shown|selected)$/i.test(name);
  const usable = (name) => SIMPLE.test(name) && !unstable(name);
  const unique = (selector, element) => {
    try {
      const found = document.querySelectorAll(selector);
      return found.length === 1 && found[0] === element;
    } catch (e) {
      return false;
    }
  };

  // A short CSS selector that matches only `element`: its id when it has a stable one, else a
  // path of tags, a few classes and positions up to the nearest stable id or the body.
  const selectorFor = (element) => {
    const parts = [];
    for (let node = element; node && node !== document.body && node !== document.documentElement; node = node.parentElement) {
      if (node.id && usable(node.id) && unique('#' + node.id, node)) {
        parts.unshift('#' + node.id);
        break;
      }
      let part = node.localName;
      if (!SIMPLE.test(part)) return null;
      const classes = [...node.classList].filter(usable).slice(0, 3);
      if (classes.length) part += '.' + classes.join('.');
      const parent = node.parentElement;
      if (parent) {
        const same = [...parent.children].filter((child) => child.localName === node.localName);
        if (same.length > 1) part += ':nth-of-type(' + (same.indexOf(node) + 1) + ')';
      }
      parts.unshift(part);
      const candidate = parts.join(' > ');
      if (unique(candidate, element)) return candidate;
      if (!parent) return null;
    }
    if (!parts.length) return null;
    const selector = parts[0].startsWith('#') ? parts.join(' > ') : 'body > ' + parts.join(' > ');
    return unique(selector, element) ? selector : null;
  };

  let cancelPicker = null;

  // Highlights the element under the pointer; a click hides it. ↑ picks the element around it,
  // ↓ goes back. Esc cancels. Resolves with the answer as JSON.
  const pick = (hint) => new Promise((resolve) => {
    cancelPicker?.();
    if (!site || !document.body) {
      resolve(JSON.stringify({ ok: false, error: 'Hiding works on websites only.' }));
      return;
    }
    const layer = document.createElement('div');
    layer.setAttribute('aria-hidden', 'true');
    layer.style.cssText = 'all: initial; position: fixed; inset: 0; z-index: 2147483647; pointer-events: none;';
    const box = document.createElement('div');
    box.style.cssText = 'all: initial; position: fixed; display: none; box-sizing: border-box; border: 2px solid #0a84ff; background: rgba(10, 132, 255, 0.18); border-radius: 3px; pointer-events: none;';
    const label = document.createElement('div');
    label.textContent = hint;
    label.style.cssText = 'all: initial; position: fixed; top: 12px; left: 50%; transform: translateX(-50%); padding: 6px 12px; border-radius: 999px; background: rgba(28, 28, 30, 0.88); color: #fff; font: 500 12px -apple-system, system-ui, sans-serif; pointer-events: none; white-space: nowrap;';
    layer.append(box, label);
    document.documentElement.appendChild(layer);

    let current = null;
    const trail = [];
    const show = (element) => {
      current = element;
      if (!element) {
        box.style.display = 'none';
        return;
      }
      const r = element.getBoundingClientRect();
      Object.assign(box.style, { display: 'block', left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' });
    };
    const target = (x, y) => {
      const element = document.elementFromPoint(x, y);
      return element && element !== document.body && element !== document.documentElement && !layer.contains(element) ? element : null;
    };
    const swallow = (event) => {
      event.preventDefault();
      event.stopImmediatePropagation();
    };
    const onMove = (event) => {
      trail.length = 0;
      show(target(event.clientX, event.clientY));
    };
    const onClick = (event) => {
      swallow(event);
      const element = current || target(event.clientX, event.clientY);
      if (!element) return;
      const selector = selectorFor(element);
      finish(selector ? { ok: true, selector } : { ok: false, error: "Koru couldn't name that element. Try the one around it with ↑." });
    };
    const onKey = (event) => {
      if (event.key === 'Escape') {
        swallow(event);
        finish({ ok: false, cancelled: true });
      } else if (event.key === 'ArrowUp' && current?.parentElement && current.parentElement !== document.body && current.parentElement !== document.documentElement) {
        swallow(event);
        trail.push(current);
        show(current.parentElement);
      } else if (event.key === 'ArrowDown' && trail.length) {
        swallow(event);
        show(trail.pop());
      } else if (event.key === 'Enter' && current) {
        onClick(event);
      }
    };
    const blocked = ['mousedown', 'mouseup', 'pointerdown', 'pointerup', 'dblclick', 'contextmenu', 'auxclick'];
    const finish = (answer) => {
      window.removeEventListener('mousemove', onMove, true);
      window.removeEventListener('click', onClick, true);
      window.removeEventListener('keydown', onKey, true);
      window.removeEventListener('scroll', onScroll, true);
      for (const type of blocked) window.removeEventListener(type, swallow, true);
      layer.remove();
      cancelPicker = null;
      resolve(JSON.stringify(answer));
    };
    const onScroll = () => show(current);
    window.addEventListener('mousemove', onMove, true);
    window.addEventListener('click', onClick, true);
    window.addEventListener('keydown', onKey, true);
    window.addEventListener('scroll', onScroll, true);
    for (const type of blocked) window.addEventListener(type, swallow, true);
    cancelPicker = () => finish({ ok: false, cancelled: true });
    window.addEventListener('pagehide', () => cancelPicker?.(), { once: true });
  });

  // Hides the element now, before the page reloads, so a pick feels instant.
  const hideNow = (selector) => {
    hidden[site] = [...(hidden[site] || []).filter((s) => s !== selector), selector];
    apply();
  };

  // Whether a typed selector is valid here, and how many elements it matches.
  const check = (selector) => {
    try {
      return JSON.stringify({ ok: true, count: document.querySelectorAll(selector).length });
    } catch (e) {
      return JSON.stringify({ ok: false, error: "That isn't a valid CSS selector." });
    }
  };

  // The list changed elsewhere (Show All from the lock, another tab): `update` holds one site's selectors.
  const update = (changes) => {
    for (const [name, selectors] of Object.entries(changes)) {
      if (selectors.length) hidden[name] = selectors; else delete hidden[name];
    }
    if (site && site in changes) apply();
  };

  Object.defineProperty(globalThis, '__koruHideElements', { value: Object.freeze({ pick, cancel: () => cancelPicker?.(), hideNow, check, update }) });
})();
