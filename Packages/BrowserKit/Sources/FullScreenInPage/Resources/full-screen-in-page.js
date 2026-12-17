// Full screen in the page (Koru): the Fullscreen API fills the page's area of the window instead
// of the screen. Runs in every frame, in the page's own world, so the page's calls reach it.
(() => {
  if (window.__koruFullScreenInPage) return;
  Object.defineProperty(window, '__koruFullScreenInPage', { value: true });

  const ELEMENT = 'data-koru-full-screen';
  const ANCESTOR = 'data-koru-full-screen-ancestor';
  const MESSAGE = '__koruFullScreenInPage';
  let current = null;
  let savedStyle = null;

  const css = `
    [${ELEMENT}] {
      position: fixed !important; inset: 0 !important; width: 100% !important; height: 100% !important;
      max-width: none !important; max-height: none !important; min-width: 0 !important; min-height: 0 !important;
      margin: 0 !important; padding: 0 !important; border: 0 !important; transform: none !important;
      z-index: 2147483647 !important; background: #000 !important; box-sizing: border-box !important;
    }
    video[${ELEMENT}] { object-fit: contain !important; }
    [${ANCESTOR}] { transform: none !important; filter: none !important; contain: none !important;
      will-change: auto !important; perspective: none !important; z-index: 2147483647 !important; }
    html:has([${ELEMENT}]) { overflow: hidden !important; }
  `;
  function addStyle() {
    if (document.getElementById('koru-full-screen-style')) return;
    const style = document.createElement('style');
    style.id = 'koru-full-screen-style';
    style.textContent = css;
    (document.head || document.documentElement).appendChild(style);
  }

  function fire(target) {
    for (const type of ['fullscreenchange', 'webkitfullscreenchange']) {
      (target && target.isConnected ? target : document).dispatchEvent(new Event(type, { bubbles: true, composed: true }));
    }
  }

  function markAncestors(element, on) {
    for (let node = element.parentElement; node; node = node.parentElement) {
      if (on) node.setAttribute(ANCESTOR, ''); else node.removeAttribute(ANCESTOR);
    }
  }

  function enter(element) {
    if (!(element instanceof Element)) return Promise.reject(new TypeError('Not an element'));
    if (current === element) return Promise.resolve();
    if (current) leave(false);
    addStyle();
    current = element;
    savedStyle = element.getAttribute('style');
    element.setAttribute(ELEMENT, '');
    markAncestors(element, true);
    if (window.parent !== window) window.parent.postMessage({ [MESSAGE]: 'enter' }, '*');
    fire(element);
    return Promise.resolve();
  }

  function leave(tellParent = true) {
    const element = current;
    if (!element) return Promise.resolve();
    current = null;
    element.removeAttribute(ELEMENT);
    markAncestors(element, false);
    if (savedStyle === null) element.removeAttribute('style'); else element.setAttribute('style', savedStyle);
    // A frame shown full screen asks its page to leave too.
    if (element instanceof HTMLIFrameElement && element.contentWindow) element.contentWindow.postMessage({ [MESSAGE]: 'leave' }, '*');
    if (tellParent && window.parent !== window) window.parent.postMessage({ [MESSAGE]: 'leave' }, '*');
    fire(element);
    return Promise.resolve();
  }

  // A frame inside this page went full screen, or left: its frame element follows.
  window.addEventListener('message', (event) => {
    const kind = event.data && event.data[MESSAGE];
    if (!kind) return;
    if (event.source === window.parent && kind === 'leave') { leave(false); return; }
    const frame = [...document.querySelectorAll('iframe, frame')].find((f) => f.contentWindow === event.source);
    if (!frame) return;
    if (kind === 'enter') enter(frame);
    else if (current === frame) leave();
  });

  window.addEventListener('keydown', (event) => {
    if (current && event.key === 'Escape') { event.stopPropagation(); leave(); }
  }, true);

  const request = function () { return enter(this); };
  for (const name of ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen']) {
    Object.defineProperty(Element.prototype, name, { value: request, configurable: true, writable: true });
  }
  if (window.HTMLVideoElement) {
    for (const name of ['webkitEnterFullscreen', 'webkitEnterFullScreen']) {
      Object.defineProperty(HTMLVideoElement.prototype, name, { value: request, configurable: true, writable: true });
    }
  }
  const exit = () => leave();
  for (const name of ['exitFullscreen', 'webkitExitFullscreen', 'webkitCancelFullScreen']) {
    Object.defineProperty(Document.prototype, name, { value: exit, configurable: true, writable: true });
  }
  const getters = {
    fullscreenElement: () => current,
    webkitFullscreenElement: () => current,
    webkitCurrentFullScreenElement: () => current,
    fullscreen: () => current !== null,
    webkitIsFullScreen: () => current !== null,
    fullscreenEnabled: () => true,
    webkitFullscreenEnabled: () => true,
  };
  for (const [name, get] of Object.entries(getters)) {
    Object.defineProperty(Document.prototype, name, { get, configurable: true });
  }
})();
