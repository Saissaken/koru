// Opens every built page at phone, tablet, laptop and desktop sizes and fails when anything
// sticks out sideways: a page wider than the screen, or an element that runs past its edge
// (content inside a horizontal scroller, like a code block or a table, is fine).
//
//   npm run build && npm run check:layout
//   SHOTS=shots npm run check:layout   # also saves a screenshot of each page at each size
//   node scripts/layout-check.mjs --json out.json   # also writes the counts (docs/SCORECARD.md)
import { chromium } from 'playwright';
import { readdir, mkdir, writeFile } from 'node:fs/promises';
import { join, relative } from 'node:path';
import { serve, DIST, BASE } from './serve.mjs';

const SHOTS = process.env.SHOTS;
const VIEWPORTS = [
  { name: 'iphone', width: 393, height: 852, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  { name: 'ipad', width: 820, height: 1180, isMobile: true, hasTouch: true, deviceScaleFactor: 1 },
  { name: 'macbook', width: 1440, height: 900, deviceScaleFactor: 1 },
  { name: 'desktop', width: 1920, height: 1080, deviceScaleFactor: 1 },
];

async function pages(dir = DIST) {
  const out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) out.push(...(await pages(full)));
    else if (entry.name === 'index.html' || (entry.name.endsWith('.html') && entry.name !== '404.html')) {
      const rel = relative(DIST, full).replace(/index\.html$/, '');
      out.push(`${BASE}/${rel}`);
    }
  }
  return out.sort();
}

// Runs in the page: what sticks out past the right edge of the screen, or gets cut off by a box
// that hides its overflow. Decorative elements (aria-hidden) may bleed; scrollers may hold more.
function overflow() {
  const width = document.documentElement.clientWidth;
  const scrolls = (el) => /(auto|scroll)/.test(getComputedStyle(el).overflowX);
  const clips = (el) => /(hidden|clip)/.test(getComputedStyle(el).overflowX);
  const bad = [];
  for (const el of document.body.querySelectorAll('*')) {
    const r = el.getBoundingClientRect();
    if (!r.width || el.closest('[aria-hidden="true"], .sr-only, .skip')) continue;
    if (getComputedStyle(el).position === 'fixed' && r.left >= width) continue; // Off-screen drawers.
    if (el.closest('.right-sidebar')) continue; // Starlight's table of contents: a fixed, full-width box whose panel stays on screen.
    let p = el.parentElement, inScroller = false, cutBy = null;
    while (p && p !== document.body) {
      if (scrolls(p)) { inScroller = true; break; }
      if (!cutBy && clips(p) && r.right > p.getBoundingClientRect().right + 1) cutBy = p;
      p = p.parentElement;
    }
    if (inScroller || (r.right <= width + 1 && !cutBy)) continue;
    const name = el.tagName.toLowerCase() + (el.id ? `#${el.id}` : '') + (el.className && typeof el.className === 'string' ? '.' + el.className.trim().split(/\s+/).join('.') : '');
    bad.push(`${name} ends at ${Math.round(r.right)}px`);
    if (bad.length >= 5) break;
  }
  return { scroll: document.documentElement.scrollWidth, width, bad };
}

const server = await serve();
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch();
const list = await pages();
const failures = [];
if (SHOTS) await mkdir(SHOTS, { recursive: true });

for (const vp of VIEWPORTS) {
  const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, isMobile: vp.isMobile, hasTouch: vp.hasTouch, deviceScaleFactor: vp.deviceScaleFactor, reducedMotion: 'reduce' });
  const page = await context.newPage();
  for (const path of list) {
    await page.goto(origin + path, { waitUntil: 'load' });
    const r = await page.evaluate(overflow);
    if (r.scroll > r.width + 1 || r.bad.length) failures.push(`${vp.name} ${path}: page ${r.scroll}px wide on a ${r.width}px screen. ${r.bad.join('; ')}`);
    if (SHOTS) {
      const name = path.slice(BASE.length + 1).replace(/\/$/, '').replace(/\//g, '_') || 'home';
      await page.screenshot({ path: join(SHOTS, `${vp.name}-${name}.jpg`), type: 'jpeg', quality: 70, fullPage: true });
    }
  }
  await context.close();
}

await browser.close();
server.close();
const jsonAt = process.argv.indexOf('--json');
if (jsonAt > 0) {
  const screens = list.length * VIEWPORTS.length;
  await writeFile(process.argv[jsonAt + 1], `${JSON.stringify({ pages: list.length, screens, failing: failures.length, failures }, null, 2)}\n`);
}
console.log(`Checked ${list.length} pages at ${VIEWPORTS.map((v) => `${v.name} ${v.width}px`).join(', ')}.`);
if (failures.length) {
  console.error(`\n${failures.length} layout problem(s):\n- ${failures.join('\n- ')}`);
  process.exit(1);
}
console.log('Nothing sticks out sideways.');
