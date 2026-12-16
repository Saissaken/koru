// Runs axe-core (WCAG 2.2 AA rules) on every built page, as a phone and as a desktop, and fails
// on any serious or critical problem. Lighthouse runs only some of axe's rules on a few pages, so
// it can show 100 while axe still finds problems.
//
//   npm run build && npm run check:axe
import { chromium } from 'playwright';
import AxeBuilder from '@axe-core/playwright';
import { serve, pages } from './serve.mjs';

const TAGS = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'];
const VIEWPORTS = { iphone: { width: 393, height: 852, isMobile: true, hasTouch: true }, desktop: { width: 1440, height: 900 } };

const server = await serve();
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch();
const list = await pages();
const problems = new Map(); // rule → { impact, help, pages: Set, nodes, sample }

for (const [name, vp] of Object.entries(VIEWPORTS)) {
  const context = await browser.newContext({ viewport: { width: vp.width, height: vp.height }, isMobile: vp.isMobile, hasTouch: vp.hasTouch, reducedMotion: 'reduce' });
  for (const path of list) {
    const page = await context.newPage();
    await page.goto(origin + path, { waitUntil: 'load' });
    const { violations } = await new AxeBuilder({ page }).withTags(TAGS).analyze();
    for (const v of violations.filter((v) => v.impact === 'serious' || v.impact === 'critical')) {
      const p = problems.get(v.id) ?? { impact: v.impact, help: v.help, pages: new Set(), nodes: 0, sample: v.nodes[0]?.target.join(' ') };
      p.pages.add(`${name} ${path}`);
      p.nodes += v.nodes.length;
      problems.set(v.id, p);
    }
    await page.close();
  }
  await context.close();
}

await browser.close();
server.close();
console.log(`axe: ${list.length} pages × ${Object.keys(VIEWPORTS).length} sizes.`);
if (problems.size) {
  for (const [id, p] of problems) {
    console.error(`- ${id} (${p.impact}): ${p.help}. ${p.nodes} element(s) on ${p.pages.size} page view(s), e.g. ${[...p.pages][0]} at ${p.sample}`);
  }
  process.exit(1);
}
console.log('No serious or critical problems.');
