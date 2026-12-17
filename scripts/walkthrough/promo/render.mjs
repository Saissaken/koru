// Renders the frames of graphics.html for the promo cut.
// Usage: node render.mjs jobs.json
// jobs.json: [{ "kind": "brand", "data": {...}, "times": [0, 0.033, ...], "durations": [...],
//               "out": "folder", "scale": 1, "alpha": true, "page": "graphics.html" }]
// Each job writes frame PNGs and a list.ffconcat (one entry per frame, with its duration), so a
// still that holds for seconds is one frame, not hundreds.
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const here = dirname(fileURLToPath(import.meta.url));
const jobs = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const mark = 'data:image/svg+xml;base64,' + readFileSync(resolve(here, '../../../docs/brand/mark-white.svg')).toString('base64');

const browser = await chromium.launch();
for (const job of jobs) {
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: job.scale ?? 1 });
  await page.goto('file://' + join(here, job.page ?? 'graphics.html'));
  await page.evaluate((src) => window.setMark(src), mark);
  await page.evaluate(() => document.fonts.ready);
  mkdirSync(job.out, { recursive: true });
  const list = ['ffconcat version 1.0'];
  for (let i = 0; i < job.times.length; i++) {
    await page.evaluate(([kind, t, data]) => window.draw(kind, t, data), [job.kind, job.times[i], job.data ?? {}]);
    const name = `f${String(i).padStart(5, '0')}.png`;
    await page.screenshot({ path: join(job.out, name), omitBackground: job.alpha ?? false, type: 'png' });
    list.push(`file ${name}`, `duration ${job.durations[i].toFixed(4)}`);
  }
  // The concat demuxer needs the last file again to honor the last duration.
  list.push(`file f${String(job.times.length - 1).padStart(5, '0')}.png`);
  writeFileSync(join(job.out, 'list.ffconcat'), list.join('\n') + '\n');
  await page.close();
  console.log(`${job.out}: ${job.times.length} frames`);
}
await browser.close();
