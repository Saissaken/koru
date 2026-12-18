# Website

The site at https://saissaken.github.io/koru/: the landing page, the docs and the Journal.
Built with [Astro](https://astro.build) and [Starlight](https://starlight.astro.build), deployed
to GitHub Pages by `.github/workflows/pages.yml` on every change to main and after every release.

```sh
cd website
npm ci
npm run dev      # http://localhost:4321/koru/ (drafts show here)
npm run build    # into dist/
npm run check:layout   # every page at iPhone, iPad, MacBook and desktop sizes
npm run check:axe        # no serious WCAG 2.2 AA problem on any page (axe)
npm run check:lighthouse   # 100 in accessibility, best practices and SEO; 95+ performance
```

## Where things come from

Most of the docs are generated, so they never drift from the app. `scripts/sync.mjs` runs before
every build and writes them (they are in `.gitignore`; edit the sources):

| Page | Source |
|---|---|
| Features (one page per section) | `docs/FEATURES.md` |
| Commands, shortcuts, agents, command line | `docs/COMMANDS.md`, `BuiltInCommands.swift`, `Shortcuts.swift` |
| Release notes, and the landing page's latest builds | `RELEASE_NOTES.md` |
| Benchmarks, and the landing page's numbers | `docs/PERFORMANCE.md`, `benchmarks/*.json` |
| Privacy and security, roadmap | `docs/SECURITY.md`, `SECURITY.md`, `docs/BACKLOG.md` |

Written by hand: the landing page (`src/pages/index.astro`), the intro, install, import and FAQ
pages (`src/content/docs/docs/`), and the Journal (`src/content/journal/`).

The download button reads the latest build from GitHub Releases when the site is built. Pages
rebuilds the site after every release, so a new nightly shows within minutes. (The page used to
ask GitHub again in the visitor's browser; GitHub's anonymous rate limit turned that into console
errors, so it doesn't any more.)

## Writing for the Journal

One Markdown file per post in `src/content/journal/`. The front matter is checked by
`src/content.config.ts`; `faq` becomes FAQ structured data, `draft: true` keeps a post off the
site. Each post gets a social image (`/og/<slug>.png`), an entry in the RSS feed, the sitemap
and `llms.txt`.

- **Honest, always.** Never claim what Koru doesn't do yet, and never a number we didn't
  measure. Say where Koru loses. Link a source for every claim about another browser.
- **One against one.** Comparisons take one browser per post (`compare:`), with a short verdict
  first, a table, where each one wins, and FAQ.
- **Calm and plain**, as in [docs/BRAND.md](../docs/BRAND.md). English only. Nothing personal
  about anyone.
- When a fact changes (a feature ships, a benchmark lands), update the post and set `updated:`.

Who we write for, how we sound, the calendar and the daily routine that writes a post every
morning are in [`editorial/`](editorial/). `node scripts/journal-check.mjs` (in CI) fails on
marketing words, exclamation marks, news or comparison posts with fewer than two sources, and a
malformed calendar.

## Compare pages

`/compare/<browser>/` puts Koru next to one browser on the same 43 features. The data is
`src/data/competitors.json`, made by `scripts/import-competitors.mjs` from the weekly competitor
profiles, and Koru's own column, `src/data/koru-matrix.json`, where every "yes" links to the
doc on main that shows it. Change Koru's column when a feature ships, never before.

## Search and answer engines

- `npm run build` then `node scripts/seo-check.mjs` checks every page for what search engines
  and AI answer engines read: a title and description of the right length and unique, a
  canonical URL, a social image, valid structured data, one `h1`, image `alt`, working internal
  links, and a place in the sitemap. CI fails on any miss (`pages.yml`), so the score stays 100.
- Every page carries `Organization` and `WebSite` data (`src/lib/seo.ts`); docs pages add
  `TechArticle` and breadcrumbs (`src/routeData.ts`), posts `BlogPosting` and `FAQPage`.
- After each deploy, `scripts/indexnow.mjs` sends the sitemap's URLs to IndexNow (Bing, which
  ChatGPT search and Copilot draw on, and others). The key is the file `public/<key>.txt`.
- Feature pages are titled "<Feature> in Koru", the words people search with.
