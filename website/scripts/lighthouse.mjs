// Runs Lighthouse on the built site, as a phone and as a desktop, and fails when a page scores
// under the floor in any category. Pick pages that stand for each kind: the landing page, the
// docs, a generated reference, the Journal and a post.
//
//   npm run build && npm run check:lighthouse
//   PAGES=/koru/,/koru/docs/ npm run check:lighthouse
//
// Floors: 100 for accessibility, best practices and SEO, where a miss is a bug. Performance gets
// 95, since a shared CI runner's timing moves by a few points from run to run.
import { execFile } from 'node:child_process';
import { readFile, mkdtemp } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import { chromium } from 'playwright';
import { serve } from './serve.mjs';

const run = promisify(execFile);
const LIGHTHOUSE = 'lighthouse@13.8.0';
const FLOOR = { performance: 95, accessibility: 100, 'best-practices': 100, seo: 100 };
const PAGES = (process.env.PAGES ?? '/koru/,/koru/docs/,/koru/docs/commands/reference/,/koru/journal/,/koru/journal/introducing-koru/,/koru/journal/koru-vs-arc/,/koru/docs/changelog/').split(',');

const server = await serve();
const origin = `http://127.0.0.1:${server.address().port}`;
const out = await mkdtemp(join(tmpdir(), 'lighthouse-'));
const failures = [];
const rows = [];

for (const formFactor of ['mobile', 'desktop']) {
  for (const path of PAGES) {
    const file = join(out, `${formFactor}-${path.replace(/\W+/g, '_')}.json`);
    const args = ['--yes', LIGHTHOUSE, origin + path, '--quiet', '--output=json', `--output-path=${file}`,
      '--only-categories=performance,accessibility,best-practices,seo',
      '--chrome-flags=--headless=new --no-sandbox'];
    if (formFactor === 'desktop') args.push('--preset=desktop');
    await run('npx', args, { env: { ...process.env, CHROME_PATH: process.env.CHROME_PATH ?? chromium.executablePath() }, maxBuffer: 1 << 26 });
    const report = JSON.parse(await readFile(file, 'utf8'));
    const scores = Object.fromEntries(Object.entries(report.categories).map(([id, c]) => [id, Math.round(c.score * 100)]));
    rows.push(`${formFactor.padEnd(8)} ${path.padEnd(40)} ${Object.values(scores).join('  ')}`);
    for (const [id, floor] of Object.entries(FLOOR)) {
      if (scores[id] >= floor) continue;
      const misses = report.categories[id].auditRefs
        .map((ref) => report.audits[ref.id])
        .filter((a) => a.score !== null && a.score < 1 && ['binary', 'numeric', 'metricSavings'].includes(a.scoreDisplayMode) && (id !== 'performance' || a.score < 0.9))
        .map((a) => `${a.id}${a.displayValue ? ` (${a.displayValue})` : ''}`);
      failures.push(`${formFactor} ${path}: ${id} ${scores[id]} < ${floor}. ${misses.join(', ')}`);
    }
  }
}

server.close();
console.log(`${'form'.padEnd(8)} ${'page'.padEnd(40)} perf a11y bp seo\n${rows.join('\n')}`);
if (failures.length) {
  console.error(`\n${failures.length} score(s) under the floor:\n- ${failures.join('\n- ')}`);
  process.exit(1);
}
console.log('Every page meets the floor.');
