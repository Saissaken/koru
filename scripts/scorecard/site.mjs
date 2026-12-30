#!/usr/bin/env node
// Measures the live website for the weekly scorecard (docs/SCORECARD.md): every page in the
// sitemap, on an iPhone, an iPad, a MacBook and a desktop screen. Only what the website's own
// checks don't measure (website/scripts: layout-check, seo-check and lighthouse on seven built
// pages):
//
//   Lighthouse   every page, live, as a phone and as a desktop
//   axe-core     WCAG 2.2 AA violations, on an iPhone and a desktop
//   Text         text under 12 px on phones and tablets
//   Requests     script errors, failed requests, third-party hosts
//   Crawlers     robots.txt at the site's root, where crawlers look for it
//
// Raw numbers only; scripts/scorecard/score.py turns them into scores.
//
// Usage: node site.mjs https://saissaken.github.io/koru/ [--out site.json] [--pages N] [--runs N]
// CHROME_PATH picks the browser for Lighthouse and Playwright (default: Playwright's Chromium).

import { writeFileSync, readFileSync } from 'node:fs';
import { chromium } from 'playwright';
import AxeBuilder from '@axe-core/playwright';
import lighthouse from 'lighthouse';
import desktopConfig from 'lighthouse/core/config/desktop-config.js';
import { launch } from 'chrome-launcher';

const args = process.argv.slice(2);
const option = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : fallback;
};
const base = new URL(args.find((a) => /^https?:/.test(a)) ?? 'http://localhost:4321/koru/');
const out = option('--out', 'site.json');
const maxPages = Number(option('--pages', '1000'));
const runs = Number(option('--runs', '1'));

// Screens people read the site on. Phones and tablets with touch, as Playwright's device list.
const VIEWPORTS = {
  iphone: { viewport: { width: 393, height: 852 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true },
  ipad: { viewport: { width: 820, height: 1180 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
  macbook: { viewport: { width: 1470, height: 956 }, deviceScaleFactor: 2 },
  desktop: { viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 },
};
const COUNTER = /^https:\/\/([^/]+\.)?cloudflareinsights\.com\//;
const CATEGORIES = ['performance', 'accessibility', 'best-practices', 'seo'];

async function text(url) {
  const response = await fetch(url);
  return { status: response.status, body: response.ok ? await response.text() : '' };
}

async function sitemapPages() {
  const index = await text(new URL('sitemap-index.xml', base));
  const maps = [...index.body.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
  const pages = [];
  for (const map of maps) {
    // The sitemap lists production URLs; measure the same paths on the server given.
    const path = new URL(map).pathname.replace(/^\/koru\//, '');
    const body = (await text(new URL(path, base))).body;
    pages.push(...[...body.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => new URL(m[1]).pathname));
  }
  return [...new Set(pages)].slice(0, maxPages);
}

// Elements with their own visible text set under 12 px (the sideways overflow check is
// website/scripts/layout-check.mjs).
async function smallText(page) {
  return page.evaluate(() => {
    let count = 0;
    for (const el of document.body.querySelectorAll('*')) {
      const rect = el.getBoundingClientRect();
      if (!rect.width || !rect.height || el.closest('[aria-hidden="true"], .sr-only')) continue;
      const own = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim());
      if (own && parseFloat(getComputedStyle(el).fontSize) < 12) count += 1;
    }
    return count;
  });
}

async function browse(paths) {
  const browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || undefined });
  const results = Object.fromEntries(paths.map((p) => [p, { viewports: {}, axe: {} }]));
  const thirdParty = new Set();
  const failed = new Set();
  for (const [name, device] of Object.entries(VIEWPORTS)) {
    const context = await browser.newContext(device);
    // Our own visits must not count: the counter's requests are still listed as third party, but
    // answered here with an empty script instead of leaving the machine.
    await context.route(COUNTER, (route) => route.fulfill({ contentType: 'text/javascript', body: '' }));
    for (const path of paths) {
      const page = await context.newPage();
      const errors = [];
      page.on('pageerror', (e) => errors.push(String(e)));
      page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
      page.on('request', (r) => {
        const host = new URL(r.url()).host;
        if (host && host !== base.host) thirdParty.add(host);
      });
      page.on('response', (r) => r.status() >= 400 && failed.add(`${r.status()} ${r.url()}`));
      await page.goto(new URL(path.replace(/^\/koru\//, ''), base).href, { waitUntil: 'networkidle' });
      const entry = results[path];
      entry.viewports[name] = { smallText: await smallText(page), errors: errors.length };
      if (name === 'iphone' || name === 'desktop') {
        const axe = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']).analyze();
        entry.axe[name] = axe.violations.map((v) => ({ id: v.id, impact: v.impact, nodes: v.nodes.length }));
      }
      await page.close();
    }
    await context.close();
  }
  await browser.close();
  return { results, thirdParty: [...thirdParty].sort(), failed: [...failed].sort() };
}

function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor(sorted.length / 2)];
}

async function lighthouseAll(paths) {
  const chrome = await launch({
    chromePath: process.env.CHROME_PATH || chromium.executablePath(),
    chromeFlags: ['--headless=new', '--no-sandbox'],
  });
  const scores = {};
  try {
    for (const path of paths) {
      scores[path] = {};
      for (const [mode, config] of [['mobile', undefined], ['desktop', desktopConfig]]) {
        const samples = [];
        for (let i = 0; i < runs; i += 1) {
          const result = await lighthouse(new URL(path.replace(/^\/koru\//, ''), base).href,
            { port: chrome.port, output: 'json', logLevel: 'error', onlyCategories: CATEGORIES, blockedUrlPatterns: ['*cloudflareinsights.com*'] }, config);
          samples.push(Object.fromEntries(CATEGORIES.map((c) => [c, Math.round(result.lhr.categories[c].score * 100)])));
        }
        scores[path][mode] = Object.fromEntries(CATEGORIES.map((c) => [c, median(samples.map((s) => s[c]))]));
      }
    }
  } finally {
    chrome.kill();
  }
  return scores;
}

const paths = await sitemapPages();
console.error(`${paths.length} pages on ${base.href}`);
const browsed = await browse(paths);
const pages = browsed.results;
const scores = await lighthouseAll(paths);
for (const path of paths) pages[path].lighthouse = scores[path];

const version = (name) => JSON.parse(readFileSync(new URL(`node_modules/${name}/package.json`, import.meta.url))).version;
const report = {
  url: base.href,
  measured_at: new Date().toISOString(),
  tools: { lighthouse: version('lighthouse'), axe: version('axe-core'), playwright: version('playwright') },
  site: {
    robots: (await text(new URL('/robots.txt', base))).status === 200,
    third_party: browsed.thirdParty,
    failed_requests: browsed.failed,
  },
  pages,
};
writeFileSync(out, JSON.stringify(report, null, 2) + '\n');
console.error(`wrote ${out}`);
