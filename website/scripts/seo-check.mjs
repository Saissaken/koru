// Checks every built page for what search engines and answer engines read, and scores the site.
// Run after `astro build`: `node scripts/seo-check.mjs [--json out.json]`. Fails on any error.
// Same rules for every page, no network, no sampling: the score only moves when the site does.
import { readFileSync, readdirSync, statSync, existsSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';

const DIST = new URL('../dist/', import.meta.url).pathname;
const SITE = 'https://saissaken.github.io';
const BASE = '/koru';

const files = (dir) => readdirSync(dir).flatMap((name) => {
  const path = join(dir, name);
  return statSync(path).isDirectory() ? files(path) : [path];
});

const attr = (tag, name) => tag.match(new RegExp(`\\s${name}\\s*=\\s*("([^"]*)"|'([^']*)')`, 'i'))?.slice(2).find((v) => v !== undefined);
const tags = (html, name) => html.match(new RegExp(`<${name}\\b[^>]*>`, 'gi')) ?? [];
const meta = (head, key) => tags(head, 'meta').find((t) => attr(t, 'name') === key || attr(t, 'property') === key);
const decode = (s) => s.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>');

// Search engine ownership files (public/google*.html) aren't pages.
const pages = files(DIST).filter((f) => f.endsWith('.html') && !/^google[0-9a-f]+\.html$/.test(f.split('/').pop()));
const sitemap = files(DIST).filter((f) => /sitemap-\d+\.xml$/.test(f))
  .flatMap((f) => [...readFileSync(f, 'utf8').matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]));
const sitemapSet = new Set(sitemap);

const urlOf = (file) => {
  const rel = relative(DIST, file).replace(/\\/g, '/');
  const path = rel === 'index.html' ? '' : rel.replace(/(^|\/)index\.html$/, '$1').replace(/\.html$/, '');
  return `${SITE}${BASE}/${path}`;
};

// Does an internal link point at something that was built?
const resolves = (href) => {
  const path = decodeURIComponent(href.split('#')[0].split('?')[0]);
  if (!path.startsWith(`${BASE}/`) && path !== BASE) return true;
  const local = join(DIST, path.slice(BASE.length));
  return existsSync(join(local, 'index.html')) || (existsSync(local) && statSync(local).isFile()) || existsSync(`${local}.html`);
};

const results = [];
const seen = { title: new Map(), description: new Map() };

for (const file of pages) {
  const html = readFileSync(file, 'utf8');
  const url = urlOf(file);
  const isErrorPage = /\/404$/.test(url);
  const head = html.slice(0, html.indexOf('</head>'));
  const body = html.slice(html.indexOf('</head>'));
  const checks = [];
  const check = (id, ok, detail = '') => checks.push({ id, ok: Boolean(ok), detail });

  const title = decode(head.match(/<title>([^<]*)<\/title>/i)?.[1] ?? '').trim();
  const description = decode(attr(meta(head, 'description') ?? '', 'content') ?? '').trim();
  const canonical = attr(tags(head, 'link').find((t) => attr(t, 'rel') === 'canonical') ?? '', 'href');
  const robots = attr(meta(head, 'robots') ?? '', 'content') ?? '';
  const h1s = (body.match(/<h1\b/gi) ?? []).length;
  const imgsNoAlt = tags(body, "img").filter((t) => !/\salt(\s|=|\/?>)/i.test(t)).length;
  const ldBlocks = [...html.matchAll(/<script[^>]*type="application\/ld\+json"[^>]*>([\s\S]*?)<\/script>/gi)].map((m) => m[1]);
  const ldValid = ldBlocks.every((b) => { try { const d = JSON.parse(b); return Boolean(d['@context'] && d['@type']); } catch { return false; } });
  const links = tags(body, 'a').map((t) => attr(t, 'href')).filter((h) => h && h.startsWith('/'));
  const broken = links.filter((h) => !resolves(h));

  check('lang', /<html[^>]*\slang="en/i.test(html));
  check('viewport', meta(head, 'viewport'));
  check('title', title.length >= 10 && title.length <= 70, `${title.length} chars: ${title}`);
  check('description', description.length >= 50 && description.length <= 170, `${description.length} chars`);
  check('canonical', canonical === url || canonical === `${url}/` || `${canonical}/` === url, `${canonical} vs ${url}`);
  check('og:title', meta(head, 'og:title'));
  check('og:description', meta(head, 'og:description'));
  check('og:image', meta(head, 'og:image'));
  check('one-h1', h1s === 1, `${h1s} h1`);
  check('img-alt', imgsNoAlt === 0, `${imgsNoAlt} images without alt`);
  check('json-ld', ldBlocks.length > 0 && ldValid, `${ldBlocks.length} blocks${ldValid ? '' : ', invalid'}`);
  check('internal-links', broken.length === 0, broken.slice(0, 5).join(' '));
  if (!isErrorPage) {
    check('indexable', !/noindex/i.test(robots), robots);
    check('in-sitemap', sitemapSet.has(url) || sitemapSet.has(`${url}/`));
    for (const [key, value] of [['title', title], ['description', description]]) {
      if (!seen[key].has(value)) seen[key].set(value, []);
      seen[key].get(value).push(url);
    }
  }
  results.push({ url, checks });
}

// Duplicates count against every page that shares the text.
for (const key of ['title', 'description']) {
  for (const [value, urls] of seen[key]) {
    for (const r of results.filter((r) => urls.includes(r.url))) {
      r.checks.push({ id: `unique-${key}`, ok: urls.length === 1, detail: urls.length > 1 ? `shared by ${urls.length} pages: ${value.slice(0, 60)}` : '' });
    }
  }
}

// Site-wide files answer engines and crawlers look for.
const site = [
  ['sitemap', sitemap.length > 0],
  ['llms.txt', existsSync(join(DIST, 'llms.txt'))],
  ['rss', existsSync(join(DIST, 'journal/rss.xml'))],
  ['indexnow-key', readdirSync(DIST).some((f) => /^[a-f0-9]{32}\.txt$/.test(f))],
].map(([id, ok]) => ({ id, ok }));

const all = [...results.flatMap((r) => r.checks), ...site];
const passed = all.filter((c) => c.ok).length;
const score = Math.round((passed / all.length) * 1000) / 10;

const byCheck = {};
for (const c of all) {
  byCheck[c.id] ??= { passed: 0, failed: 0 };
  byCheck[c.id][c.ok ? 'passed' : 'failed'] += 1;
}

console.log(`SEO check: ${pages.length} pages, ${passed}/${all.length} checks passed, score ${score}`);
for (const [id, n] of Object.entries(byCheck)) if (n.failed) console.log(`  ${id}: ${n.failed} failing`);
const failures = results.flatMap((r) => r.checks.filter((c) => !c.ok).map((c) => `${r.url} ${c.id} ${c.detail}`))
  .concat(site.filter((c) => !c.ok).map((c) => `site ${c.id}`));
for (const line of failures.slice(0, 200)) console.log(`::error::${line}`);

const jsonAt = process.argv.indexOf('--json');
if (jsonAt > 0) writeFileSync(process.argv[jsonAt + 1], `${JSON.stringify({ pages: pages.length, checks: all.length, passed, score, byCheck }, null, 2)}\n`);
process.exit(failures.length ? 1 : 0);
