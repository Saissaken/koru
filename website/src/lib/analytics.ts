// Counts page views of the website (never the app) with Cloudflare Web Analytics: no cookies,
// nothing stored in the browser, no query strings. docs/PRIVACY.md and the FAQ say so to
// visitors; change them together with this file.
//
// The token is public by design: it only names the site the views belong to. The script loads on
// the published site alone, so local previews and CI are never counted.
const HOST = 'saissaken.github.io';
const TOKEN = '9fe503f7ab0f447183bdf801da766e88';

export const analytics = `if (location.hostname === '${HOST}') {
  const s = document.createElement('script');
  s.type = 'module';
  s.src = 'https://static.cloudflareinsights.com/beacon.min.js';
  s.dataset.cfBeacon = '{"token":"${TOKEN}"}';
  document.head.append(s);
}`;
