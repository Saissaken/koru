// Renders background.svg into background.png and background@2x.png for the disk image.
// Run from the repository root: node scripts/dmg/render-background.js
// It needs Playwright with Chromium and the Inter font; the release job only uses the PNGs.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

(async () => {
  const dir = __dirname;
  const svg = fs.readFileSync(path.join(dir, 'background.svg'), 'utf8');
  const browser = await chromium.launch();
  for (const [scale, name] of [[1, 'background.png'], [2, 'background@2x.png']]) {
    const page = await browser.newPage({ viewport: { width: 660, height: 420 }, deviceScaleFactor: scale });
    await page.setContent(`<style>html,body{margin:0}</style>${svg}`);
    await page.screenshot({ path: path.join(dir, name), omitBackground: false });
    await page.close();
  }
  await browser.close();
})();
