// Imports a week's competitor profiles into src/data/competitors.json, which the
// /compare/<slug>/ pages are built from. Run from website/ after each weekly snapshot:
//   node scripts/import-competitors.mjs <snapshot-dir> [browsers.md]
// A profile follows research/competitors/TEMPLATE.md: front matter, a one-line summary, a
// "Feature matrix" of [key] value — note lines, a "Sources:" line, and "Recent features".
// Only browsers that run on a Mac, are not long gone, and have a mostly known, sourced matrix
// get a page: the TOP most installed through Homebrew in the last year (the best public signal
// of Mac interest, read from the master list browsers.md), plus Safari, which ships with macOS.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const dir = process.argv[2];
if (!dir) { console.error('usage: node scripts/import-competitors.mjs <snapshot-dir>'); process.exit(2); }

const KORU = JSON.parse(readFileSync(new URL('../src/data/koru-matrix.json', import.meta.url), 'utf8'));
const KEYS = Object.keys(KORU.rows);
const VALUES = new Set(['yes', 'no', 'partial', 'paid', 'extension', 'unknown']);
// Arc stops working on 2026-12-22, but people leaving it search for comparisons for months.
const KEEP_DISCONTINUED = new Set(['arc']);
const MIN_KNOWN = 24; // of 43 rows; below that a page would mostly say "unknown".
const TOP = 20;
const ALWAYS = new Set(['safari']);

// Homebrew installs in the last 365 days per slug, from the master list's mac-install column.
const installs = {};
if (process.argv[3]) {
  for (const line of readFileSync(process.argv[3], 'utf8').split('\n')) {
    const cells = line.split('|').map((c) => c.trim());
    if (cells.length < 10 || !/^[a-z0-9-]+$/.test(cells[2] ?? '')) continue;
    const n = line.match(/`[^`]+`\s*\((?:brew 365d\s*)?([\d,]+)\)/)?.[1];
    if (n) installs[cells[2]] = Number(n.replace(/,/g, ''));
  }
}

const urls = (text) => [...text.matchAll(/https?:\/\/[^\s)\];,]+/g)].map((m) => m[0].replace(/[.]$/, ''));

function parse(text) {
  const [, head, body] = text.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/) ?? [];
  if (!head) return null;
  const meta = Object.fromEntries(head.split('\n').map((l) => {
    const i = l.indexOf(':');
    return [l.slice(0, i).trim(), l.slice(i + 1).split('  #')[0].trim()];
  }));
  const sections = {};
  let current = '_intro';
  for (const line of body.split('\n')) {
    if (line.startsWith('## ')) current = line.slice(3).trim();
    else (sections[current] ??= []).push(line);
  }
  return { meta, sections };
}

function matrix(lines = []) {
  const rows = {};
  for (const line of lines) {
    const m = line.match(/^- \[([^\]]+)\]\s*([a-z]+)?\s*(?:—\s*(.*))?$/);
    if (!m || !KEYS.includes(m[1])) continue;
    const value = VALUES.has(m[2]) ? m[2] : 'unknown';
    rows[m[1]] = { value, ...(m[3] ? { note: m[3].trim() } : {}) };
  }
  return rows;
}

const out = [];
for (const file of readdirSync(dir).filter((f) => f.endsWith('.md')).sort()) {
  const parsed = parse(readFileSync(join(dir, file), 'utf8'));
  if (!parsed) continue;
  const { meta, sections } = parsed;
  const slug = meta.slug || file.replace(/\.md$/, '');
  const status = meta.status ?? 'unknown';
  const onMac = /\bmac/i.test(meta.platforms ?? '');
  const gone = /discontinued|unknown/i.test(status) && !KEEP_DISCONTINUED.has(slug);
  const rows = matrix(sections['Feature matrix']);
  const known = Object.values(rows).filter((r) => r.value !== 'unknown').length;
  const sourceLines = (sections['Feature matrix'] ?? []).filter((l) => /^Sources?:/i.test(l)).join(' ');
  const recent = (sections['Recent features'] ?? [])
    .map((l) => l.match(/^- \[([^\]]+)\]\s*(\d{4}-\d{2}(?:-\d{2})?)?\s*(.*?)\s+—\s+(https?:\/\/\S+)/))
    .filter(Boolean).slice(0, 5)
    .map(([, key, date, text, url]) => ({ key, date: date ?? '', text, url }));
  const sources = [...new Set([...urls(sourceLines), ...recent.map((r) => r.url)])];
  const brew = installs[slug] ?? 0;
  const site = ((sections.Links ?? []).find((l) => l.startsWith('- Site:')) ?? '').match(/https?:\/\/\S+/)?.[0] ?? '';
  const summary = (sections._intro ?? []).filter((l) => l.trim() && !l.startsWith('#')).join(' ').trim();
  const eligible = onMac && !gone && known >= MIN_KNOWN && sources.length > 0;
  out.push({ eligible,
    slug, name: meta.name, maker: meta.maker, engine: meta.engine, source: meta.source,
    platforms: meta.platforms, price: meta.price, status, snapshot: meta.snapshot, site, summary,
    brew, rows, sources, recent,
  });
}

out.sort((a, b) => b.brew - a.brew || a.name.localeCompare(b.name));
let ranked = 0;
for (const c of out) {
  c.page = c.eligible && (ALWAYS.has(c.slug) || ranked++ < TOP);
  delete c.eligible;
  if (!c.page) { delete c.rows; delete c.recent; delete c.sources; }
}
const target = new URL('../src/data/competitors.json', import.meta.url);
writeFileSync(target, JSON.stringify({ snapshot: out.find((c) => c.snapshot)?.snapshot ?? '', browsers: out }, null, 1) + '\n');
console.log(`${out.length} profiles, ${out.filter((c) => c.page).length} get a page.`);
