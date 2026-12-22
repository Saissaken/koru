// Koru WebRTC IP protection. Runs in the page's own world, in every frame, before the page's
// scripts. `koruWebRTCProtection` (set right before this file, in the same function, so the page
// can't read it) lists the sites that are allowed; `koruWebRTCHandler` names the handler.
// Every RTCPeerConnection is made relay-only (iceTransportPolicy "relay"): it can only connect
// through the site's TURN servers, so no STUN request and no local or other-network address can
// show your IP. Same-origin frames the page makes get the same guard before it can reach them.
(() => {
  const settings = typeof koruWebRTCProtection === 'object' ? koruWebRTCProtection : { allowedSites: [] };
  const topHost = (() => {
    try {
      const ancestors = location.ancestorOrigins;
      const origin = ancestors && ancestors.length ? ancestors[ancestors.length - 1] : location.origin;
      return new URL(origin).hostname.replace(/^www\./, '');
    } catch (error) {
      return location.hostname.replace(/^www\./, '');
    }
  })();
  // The handler's name is random for each launch (`koruWebRTCHandler`, set like the settings).
  const handlers = window.webkit && window.webkit.messageHandlers;
  const handler = handlers && typeof koruWebRTCHandler === 'string' ? handlers[koruWebRTCHandler] : undefined;
  const report = (message) => { try { handler && handler.postMessage(message); } catch (error) {} };
  // A new page clears the badge, on allowed sites too.
  if (window === window.top) report({ type: 'page' });
  if (settings.allowedSites.some((site) => topHost === site || topHost.endsWith('.' + site))) return;

  const guarded = new WeakSet();
  // Taken before the page's scripts run, so a page can't swap them to get around the guard.
  const apply = Reflect.apply;
  const sourceOf = Function.prototype.toString;
  const later = window.setTimeout;
  const isNative = (fn) => {
    try { return /\{\s*\[native code\]\s*\}\s*$/.test(apply(sourceOf, fn, [])); } catch (error) { return false; }
  };
  const hasTURN = (config) => {
    const servers = config && Array.isArray(config.iceServers) ? config.iceServers : [];
    return servers.some((server) => [].concat(server && server.urls || server && server.url || [])
      .some((url) => /^turns?:/i.test(String(url))));
  };
  const relay = (config) => Object.assign({}, config || {}, { iceTransportPolicy: 'relay' });

  const guard = (win) => {
    let Native;
    try { Native = win.RTCPeerConnection; } catch (error) { return; }
    if (typeof Native !== 'function' || guarded.has(Native)) return;
    // Not WebKit's own: this script's copy in that frame guarded it already. Hooking that frame
    // again would wrap every DOM call there twice.
    if (!isNative(Native)) { guarded.add(Native); return; }
    const nativeSetConfiguration = Native.prototype.setConfiguration;
    function RTCPeerConnection(config, ...rest) {
      if (!new.target) throw new TypeError("Constructor RTCPeerConnection requires 'new'");
      const connection = Reflect.construct(Native, [relay(config), ...rest], new.target);
      if (!hasTURN(config)) {
        // No TURN server: it can't connect at all while protected. Say so once.
        let said = false;
        const tell = () => { if (!said) { said = true; report({ type: 'blocked' }); } };
        // Relay-only with no TURN server, WebKit may stay "gathering" for good: say so after 3 s too.
        connection.addEventListener('icegatheringstatechange', () => {
          if (connection.iceGatheringState === 'complete') tell();
          if (connection.iceGatheringState === 'gathering') apply(later, window, [tell, 3000]);
        });
        connection.addEventListener('iceconnectionstatechange', () => {
          if (connection.iceConnectionState === 'failed') tell();
        });
      }
      return connection;
    }
    // No link back to the native constructor: not through the prototype chain, not through `constructor`.
    RTCPeerConnection.prototype = Native.prototype;
    if (typeof Native.generateCertificate === 'function') {
      RTCPeerConnection.generateCertificate = Native.generateCertificate.bind(Native);
    }
    Object.defineProperty(Native.prototype, 'constructor', { value: RTCPeerConnection, writable: true, configurable: true });
    if (typeof nativeSetConfiguration === 'function') {
      Object.defineProperty(Native.prototype, 'setConfiguration', {
        value: function setConfiguration(config) { return nativeSetConfiguration.call(this, relay(config)); },
        writable: true, configurable: true,
      });
    }
    guarded.add(Native);
    guarded.add(RTCPeerConnection);
    for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection']) {
      try {
        if (win[name] === Native) {
          Object.defineProperty(win, name, { value: RTCPeerConnection, writable: true, configurable: true });
        }
      } catch (error) {}
    }
    hookFrames(win);
  };

  // A frame the page makes (about:blank, srcdoc) gets the guard before the page can use it.
  const guardFrames = (win) => {
    try {
      for (let index = 0; index < win.length; index += 1) guard(win[index]);
    } catch (error) {}
  };

  function hookFrames(win) {
    const after = (proto, name) => {
      const original = proto && Object.getOwnPropertyDescriptor(proto, name);
      if (!original || typeof original.value !== 'function') return;
      Object.defineProperty(proto, name, {
        ...original,
        // `arguments`, not rest and spread: JavaScriptCore forwards it without making an array,
        // and these run on every DOM insert a page makes.
        value: function () {
          const result = apply(original.value, this, arguments);
          guardFrames(win);
          return result;
        },
      });
    };
    const afterSetter = (proto, name) => {
      const original = proto && Object.getOwnPropertyDescriptor(proto, name);
      if (!original || typeof original.set !== 'function') return;
      Object.defineProperty(proto, name, {
        ...original,
        set(value) {
          apply(original.set, this, [value]);
          guardFrames(win);
        },
      });
    };
    const beforeGetter = (proto, name) => {
      const original = proto && Object.getOwnPropertyDescriptor(proto, name);
      if (!original || typeof original.get !== 'function') return;
      Object.defineProperty(proto, name, {
        ...original,
        get() {
          const value = apply(original.get, this, []);
          if (value) guard(name === 'contentWindow' ? value : value.defaultView);
          return value;
        },
      });
    };
    try {
      for (const name of ['appendChild', 'insertBefore', 'replaceChild']) after(win.Node.prototype, name);
      for (const name of ['append', 'prepend', 'before', 'after', 'replaceWith', 'replaceChildren', 'moveBefore',
        'insertAdjacentElement', 'insertAdjacentHTML', 'setHTML', 'setHTMLUnsafe']) {
        after(win.Element.prototype, name);
      }
      for (const name of ['before', 'after', 'replaceWith']) after(win.CharacterData && win.CharacterData.prototype, name);
      for (const name of ['append', 'prepend', 'replaceChildren', 'moveBefore', 'write', 'writeln', 'execCommand']) {
        after(win.Document.prototype, name);
      }
      for (const name of ['append', 'prepend', 'replaceChildren', 'moveBefore', 'setHTML', 'setHTMLUnsafe']) {
        after(win.ShadowRoot && win.ShadowRoot.prototype, name);
      }
      for (const name of ['insertNode', 'surroundContents']) after(win.Range && win.Range.prototype, name);
      for (const name of ['innerHTML', 'outerHTML']) afterSetter(win.Element.prototype, name);
      afterSetter(win.ShadowRoot && win.ShadowRoot.prototype, 'innerHTML');
      // Frames in the page's own HTML: mutation records arrive before the parser runs the next
      // script. Only while the parser runs: after that, every insert goes through the hooks above,
      // and an observer on the whole document would make every DOM change the page makes cost a
      // record (Speedometer: docs/PERFORMANCE.md). A frame's load event can fire inside the insert
      // itself; capture sees it first.
      const doc = win.document;
      if (doc.readyState === 'loading') {
        const parsing = new win.MutationObserver(() => guardFrames(win));
        parsing.observe(doc, { childList: true, subtree: true });
        // Trusted only: a page firing its own DOMContentLoaded mustn't stop the observer early.
        const parsed = (event) => {
          if (!event.isTrusted) return;
          doc.removeEventListener('DOMContentLoaded', parsed, true);
          parsing.disconnect();
          guardFrames(win);
        };
        doc.addEventListener('DOMContentLoaded', parsed, true);
      }
      doc.addEventListener('load', () => guardFrames(win), true);
      for (const type of ['HTMLIFrameElement', 'HTMLFrameElement', 'HTMLObjectElement']) {
        const proto = win[type] && win[type].prototype;
        beforeGetter(proto, 'contentWindow');
        beforeGetter(proto, 'contentDocument');
      }
      const nativeOpen = win.open;
      if (typeof nativeOpen === 'function') {
        Object.defineProperty(win, 'open', {
          value: function open(...args) {
            const opened = Reflect.apply(nativeOpen, this, args);
            if (opened) guard(opened);
            return opened;
          },
          writable: true, configurable: true,
        });
      }
    } catch (error) {}
  }

  guard(window);
})();
