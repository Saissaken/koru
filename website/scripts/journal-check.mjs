// Checks the Journal's posts and calendar against the rules in website/editorial/VOICE.md.
// Run from website/: `node scripts/journal-check.mjs`. No network. Fails on any miss.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('..', import.meta.url).pathname;
const POSTS = join(ROOT, 'src/content/journal');
const CALENDAR = join(ROOT, 'editorial/CALENDAR.md');

// Marketing words VOICE.md asks us not to use.
const BANNED = [
  'blazing', 'lightning-fast', 'leverage', 'leverages', 'harness', 'harnesses', 'revolutionary',
  'game-changing', 'game changer', 'game-changer', 'next-level', 'ultimate', 'best-in-class',
  'world-class', 'seamless', 'seamlessly', 'effortless', 'effortlessly', 'frictionless',
  'unleash', 'supercharge', 'supercharged', 'cutting-edge',
];

const errors = [];
const fail = (file, message) => errors.push(`${file}: ${message}`);

const frontMatter = (text) => {
  const match = text.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
  return match ? { head: match[1], body: match[2] } : null;
};
const field = (head, name) => head.match(new RegExp(`^${name}:\\s*(.*)$`, 'm'))?.[1]?.trim();

// Prose only: no code, no link targets, no link labels (they quote other sites' names).
const prose = (body) => body
  .replace(/```[\s\S]*?```/g, ' ')
  .replace(/`[^`]*`/g, ' ')
  .replace(/\[[^\]]*\]\([^)]*\)/g, ' ')
  .replace(/https?:\/\/\S+/g, ' ');

const externalLinks = (body) => new Set(
  [...body.matchAll(/\]\((https?:\/\/[^)\s]+)\)/g)].map((m) => m[1])
    .filter((url) => !url.startsWith('https://saissaken.github.io/koru')),
);

for (const name of readdirSync(POSTS).filter((f) => f.endsWith('.md'))) {
  const parsed = frontMatter(readFileSync(join(POSTS, name), 'utf8'));
  if (!parsed) { fail(name, 'no front matter'); continue; }
  const { head, body } = parsed;
  if (field(head, 'draft') === 'true') continue;

  const text = prose(body).toLowerCase();
  for (const word of BANNED) {
    if (new RegExp(`(^|[^a-z-])${word}([^a-z-]|$)`).test(text)) fail(name, `uses "${word}" (see editorial/VOICE.md)`);
  }
  if (/!\s/.test(prose(body).replace(/^#.*$/gm, ''))) fail(name, 'uses an exclamation mark');

  const tags = field(head, 'tags') ?? '';
  const needsSources = field(head, 'compare') || /\b(news|timely)\b/.test(tags);
  if (needsSources && externalLinks(body).size < 2) {
    fail(name, 'a comparison or news post needs at least two linked sources');
  }
}

// The calendar: one row per date, dates in order, a known kind and status.
const KINDS = new Set(['weekly', 'guide', 'timely', 'engineering', 'compare', 'tip']);
const rows = readFileSync(CALENDAR, 'utf8').split('\n')
  .map((line) => line.match(/^\|\s*(\d{4}-\d{2}-\d{2})\s*\|\s*`(\w+)`\s*\|.*\|\s*([^|]+?)\s*\|$/))
  .filter(Boolean);
let previous = '';
for (const [, date, kind, status] of rows) {
  if (date < previous) fail('CALENDAR.md', `${date} is out of order`);
  previous = date;
  if (!KINDS.has(kind)) fail('CALENDAR.md', `${date} has unknown kind "${kind}"`);
  if (!/^(planned|published: \S+\.md|skipped: .+)$/.test(status)) {
    fail('CALENDAR.md', `${date} has status "${status}"; use planned, published: <file> or skipped: <why>`);
  }
  if (status.startsWith('published: ')) {
    const file = status.slice('published: '.length);
    if (!readdirSync(POSTS).includes(file)) fail('CALENDAR.md', `${date} points to missing ${file}`);
  }
}
if (rows.length === 0) fail('CALENDAR.md', 'no rows found');

// Koru's column on the /compare/ pages: every yes or partial points to a doc on main.
const KORU = JSON.parse(readFileSync(join(ROOT, 'src/data/koru-matrix.json'), 'utf8')).rows;
for (const [key, cell] of Object.entries(KORU)) {
  if (!['yes', 'no', 'partial', 'paid', 'extension', 'unknown'].includes(cell.value)) fail('koru-matrix.json', `${key} has value "${cell.value}"`);
  if (['yes', 'partial'].includes(cell.value)) {
    const file = (cell.doc ?? '').split('#')[0];
    if (!file || !existsSync(join(ROOT, '..', file))) fail('koru-matrix.json', `${key} needs a doc that exists (has "${cell.doc ?? ''}")`);
  }
}

if (errors.length) {
  console.error(errors.join('\n'));
  process.exit(1);
}
console.log(`Journal check: ${readdirSync(POSTS).length} posts, ${rows.length} calendar rows, all good.`);
