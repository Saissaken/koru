// Serves dist/ under /koru as GitHub Pages does (gzip for text, a 10-minute cache), for the
// layout and Lighthouse checks. Without compression Lighthouse scores a page slower than visitors see it.
import { createServer } from 'node:http';
import { readFile, readdir } from 'node:fs/promises';
import { extname, join, relative } from 'node:path';
import { gzipSync } from 'node:zlib';

export const DIST = new URL('../dist/', import.meta.url).pathname;
export const BASE = '/koru';

const types = { '.html': 'text/html', '.css': 'text/css', '.js': 'text/javascript', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.json': 'application/json', '.xml': 'application/xml', '.txt': 'text/plain', '.woff2': 'font/woff2' };

export function serve(port = 0) {
  const server = createServer(async (req, res) => {
    let path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    if (!path.startsWith(BASE)) { res.writeHead(404).end(); return; }
    path = path.slice(BASE.length) || '/';
    if (path.endsWith('/')) path += 'index.html';
    try {
      let body = await readFile(join(DIST, path));
      const type = types[extname(path)] ?? 'application/octet-stream';
      const headers = { 'content-type': type, 'cache-control': 'max-age=600' };
      if (/text|javascript|json|xml|svg/.test(type) && /gzip/.test(req.headers['accept-encoding'] ?? '')) {
        body = gzipSync(body);
        headers['content-encoding'] = 'gzip';
      }
      res.writeHead(200, headers).end(body);
    } catch {
      res.writeHead(404).end('not found');
    }
  });
  return new Promise((resolve) => server.listen(port, '127.0.0.1', () => resolve(server)));
}

/** Every built page's path, like /koru/docs/. */
export async function pages(dir = DIST) {
  const out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) out.push(...(await pages(full)));
    // Search-console verification files (google….html) are not pages.
    else if (entry.name === 'index.html' || (entry.name.endsWith('.html') && entry.name !== '404.html' && !entry.name.startsWith('google'))) {
      const rel = relative(DIST, full).replace(/index\.html$/, '');
      out.push(`${BASE}/${rel}`);
    }
  }
  return out.sort();
}
