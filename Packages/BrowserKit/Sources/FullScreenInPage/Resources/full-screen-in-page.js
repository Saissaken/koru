// Full screen in the page (Koru): the Fullscreen API fills the page's area of the window instead
// of the screen. Runs in every frame, in the page's own world, so the page's calls reach it.
// Koru wraps it in a function that defines NAME, random for each launch, so a page can't tell
// Koru from Safari by a fixed name.
const ELEMENT = `data-${NAME.toLowerCase()}`;
const ANCESTOR = `data-${NAME.toLowerCase()}-a`;
let current = null;
let removalWatch = null;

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
`;

// The rules go where the element lives: the document, or the shadow root of a web component.
function addStyle(root) {
  const host = root instanceof ShadowRoot ? root : document.head || document.documentElement;
  if (host.querySelector(`style[${ELEMENT}-style]`)) return;
  const style = document.createElement('style');
  style.setAttribute(`${ELEMENT}-style`, '');
  style.textContent = css;
  host.appendChild(style);
}

// Every ancestor up to the document, through shadow roots, so none traps a fixed element.
function ancestors(element) {
  const result = [];
  for (let node = element; node;) {
    const parent = node.parentElement || (node.getRootNode() instanceof ShadowRoot ? node.getRootNode().host : null);
    if (parent) result.push(parent);
    node = parent;
  }
  return result;
}

function fire(target) {
  for (const type of ['fullscreenchange', 'webkitfullscreenchange']) {
    (target && target.isConnected ? target : document).dispatchEvent(new Event(type, { bubbles: true, composed: true }));
  }
}

// The frame's page, so the message goes there only when its address is known.
function tellParent(kind) {
  if (window.parent === window) return;
  const origin = (location.ancestorOrigins && location.ancestorOrigins[0]) || '*';
  window.parent.postMessage({ [NAME]: kind }, origin === 'null' ? '*' : origin);
}

// What the page's `document.fullscreenEnabled` said before: false in a frame without permission.
const nativeEnabled = Object.getOwnPropertyDescriptor(Document.prototype, 'fullscreenEnabled')?.get
  || Object.getOwnPropertyDescriptor(Document.prototype, 'webkitFullscreenEnabled')?.get;
const enabled = () => (nativeEnabled ? Boolean(nativeEnabled.call(document)) : window.parent === window);

function enter(element, byFrame = false) {
  if (!(element instanceof Element)) return Promise.reject(new TypeError('Not an element'));
  // Like real full screen: only on a click or key press, and only where the page allows it.
  if (!byFrame && (!enabled() || (navigator.userActivation && !navigator.userActivation.isActive))) {
    return Promise.reject(new TypeError('Full screen needs a click or a key press'));
  }
  if (current === element) return Promise.resolve();
  if (current) leave(false);
  const root = element.getRootNode();
  addStyle(root);
  if (root instanceof ShadowRoot) addStyle(document);
  current = element;
  element.setAttribute(ELEMENT, '');
  for (const node of ancestors(element)) node.setAttribute(ANCESTOR, '');
  // An element taken out of the page leaves full screen, as in Safari.
  removalWatch = new MutationObserver(() => { if (current && !current.isConnected) leave(); });
  removalWatch.observe(document, { childList: true, subtree: true });
  // A frame that loads another page leaves too: the new page knows nothing of it.
  if (element instanceof HTMLIFrameElement) element.addEventListener('load', () => { if (current === element) leave(); }, { once: true });
  tellParent('enter');
  fire(element);
  return Promise.resolve();
}

function leave(parentToo = true) {
  // A frame always tells its page, which may still stretch it after a reload.
  if (!current) {
    if (parentToo) tellParent('leave');
    return Promise.resolve();
  }
  const element = current;
  current = null;
  removalWatch?.disconnect();
  removalWatch = null;
  element.removeAttribute(ELEMENT);
  for (const node of ancestors(element)) node.removeAttribute(ANCESTOR);
  for (const node of document.querySelectorAll(`[${ANCESTOR}]`)) node.removeAttribute(ANCESTOR);
  // A frame shown full screen asks its page to leave too.
  if (element instanceof HTMLIFrameElement && element.contentWindow) element.contentWindow.postMessage({ [NAME]: 'leave' }, '*');
  if (parentToo) tellParent('leave');
  fire(element);
  return Promise.resolve();
}

// A frame inside this page went full screen, or left: its frame element follows. Only a frame
// the page lets go full screen (allowfullscreen, or allow="fullscreen") can stretch.
window.addEventListener('message', (event) => {
  const kind = event.data && event.data[NAME];
  if (!kind) return;
  if (event.source === window.parent && kind === 'leave') { leave(false); return; }
  const frame = [...document.querySelectorAll('iframe, frame')].find((f) => f.contentWindow === event.source);
  if (!frame) return;
  if (kind === 'enter' && (frame.allowFullscreen || /(^|;)\s*fullscreen\b/.test(frame.allow || ''))) enter(frame, true);
  else if (kind === 'leave' && current === frame) leave();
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
  fullscreenEnabled: enabled,
  webkitFullscreenEnabled: enabled,
};
for (const [name, get] of Object.entries(getters)) {
  Object.defineProperty(Document.prototype, name, { get, configurable: true });
}
