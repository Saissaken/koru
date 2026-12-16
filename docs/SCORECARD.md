# Scorecard

Koru's objectives, one number per area, measured the same way every week by a script, so work can
chase points instead of opinions. Everything a modern digital product is gets a score: the app's
speed, the code, security, privacy, accessibility, the website and docs, search and answer
engines, how fast work ships, and the community.

- **Latest results:** [`scorecard/` on the `metrics` branch](https://github.com/Saissaken/koru/blob/metrics/scorecard/README.md)
  (`README.md`, `latest.json`, and `history.jsonl` with one line a week).
- **Objectives:** [`scripts/scorecard/objectives.json`](../scripts/scorecard/objectives.json):
  each metric's name, source, unit, direction, floor, target and weight.
- **Workflow:** [`.github/workflows/scorecard.yml`](../.github/workflows/scorecard.yml), Mondays
  at 13:17 UTC (after the AI visibility run) and by hand. A pull request that changes the scorecard runs it on three pages and
  publishes nothing.

## How a score works

Each metric scores **0 at its floor and 100 at its target**, linearly in between and clamped.
Growth counts (stars, downloads, contributors, search clicks) use a log scale, so going from 0 to
10 stars counts about as much as going from 1,000 to 10,000. An area is the weighted mean of its *measured* metrics;
the total is the plain mean of the areas, so no area can buy points for another.

A metric whose source is missing is **not measured**: it is left out and listed at the bottom of
the report. It never counts as zero or as full marks. "Measured: 5 of 9" next to an area says how
much of it the score covers.

## Rules that keep it honest

1. **The script measures, nobody types a number.** Every value comes from a tool or an API listed
   in `objectives.json`. The one exception, the app's UI scorecard
   ([audits/UI_SCORECARD.md](audits/UI_SCORECARD.md)), is marked "reviewed, not automated".
2. **Targets are set before the work, and move only on their own.** A floor or target changes in a
   pull request of its own, with a row in [Changes](#changes) that says why. Never in the pull
   request that moves the metric, and never to make a score look better: a target only moves
   further away (harder) unless the metric was wrong.
3. **Same conditions every week.** Pinned tool versions (`scripts/scorecard/package-lock.json`,
   recorded in each result), a clean GitHub runner, the live site that search engines see, every
   page in the sitemap (no picking pages), the worst page for Lighthouse rather than the average.
4. **Raw values are kept.** `history.jsonl` stores each week's values and scores, so a formula
   change can be replayed on old data and trends can't be rewritten.
5. **Gaming a metric is a bug.** A change that raises a number without making the product better
   for people (hiding a page from the sitemap, skipping a check) is reverted.
6. **One source per number.** The scorecard reads the measurements that already exist and never
   copies them: [PERFORMANCE.md](PERFORMANCE.md) and `benchmarks/app-macos.json` for the app,
   [BENCHMARKS.md](BENCHMARKS.md) and `benchmarks/browsers.json` against other browsers,
   `benchmarks/architecture.json` (`scripts/architecture_score.py`) for the code,
   [SECURITY_CHECKS.md](SECURITY_CHECKS.md) and `scripts/privacy-check.py` for security and privacy,
   the website's `layout-check.mjs` and `seo-check.mjs`, and the AI visibility benchmark
   ([GROWTH.md](GROWTH.md), `visibility/history.jsonl` on the `metrics` branch).
   `scripts/scorecard/site.mjs` measures only what none of them do.

## Areas

| Area | What it measures | Measured by |
|---|---|---|
| App performance | Speedometer, JetStream, MotionMark and memory with 40 tabs as a share of Safari on the same Mac; launch, ⌘T typing, open a page, switch tab, memory at launch against their budgets | `browser-bench` (Sundays), app benchmarks on CI |
| Code quality | Architecture score; share of main's CI runs that passed | `architecture_score.py`, Actions API |
| Security | OpenSSF Scorecard (0 to 10); open code scanning alerts; secret scan on main | `ossf/scorecard`, code scanning API, `security.yml` |
| Privacy | Every entitlement and host has a reason; third-party hosts the website contacts | `privacy-check.py`, `site.mjs` |
| Accessibility and UX | WCAG 2.2 AA problems (axe) on the website; Lighthouse accessibility; the app's UI scorecard; UI strings translated | `site.mjs`, `UI_SCORECARD.md`, String Catalogs |
| Website and docs | Lighthouse performance on phones and desktop, best practices, on every live page; nothing sticks out sideways on an iPhone, iPad, MacBook or desktop screen; text under 12 px on phones; script errors; broken links | `site.mjs`, `layout-check.mjs`, `seo-check.mjs` |
| Search and answer engines | Lighthouse SEO; the SEO check on every page; `robots.txt` at the site's root; AI answers that name or cite Koru; clicks from Google Search | `site.mjs`, `seo-check.mjs`, `visibility.yml`, Search Console API |
| Delivery speed | Pull request opened to merged; CI wall time; pull requests open over 2 hours; builds released a week | Pulls and Actions API |
| Community and reach | Stars; downloads; contributors; time to first reply on issues | Repos, releases and issues API |

The website is measured on four screens: iPhone (393×852, touch), iPad (820×1180, touch),
MacBook (1470×956) and desktop (1920×1080). Lighthouse runs every page in mobile and desktop mode.

## The weekly loop

After each Monday run, a Claude session reads the latest `README.md` on the `metrics` branch and
works its **Chase next** list: the five metrics that would add the most to the total if they
reached their target. Each fix is a normal small pull request; the next Monday's run shows whether
it moved the number. That session starts once the first version's features are in.

## Not measured yet, and what turns each on

| Metric | What it needs |
|---|---|
| Koru vs Safari benchmarks | The first `browser-bench.yml` run writes `benchmarks/browsers.json` |
| Architecture score | `scripts/architecture_score.py` and its baseline on main |
| App UI scorecard | `docs/audits/UI_SCORECARD.md` on main |
| UI strings translated | The String Catalog on main |
| AI answers that name or cite Koru | API keys for the answer engines in the repository's secrets ([growth/README.md](../growth/README.md)) |
| Clicks from Google Search | The site verified in Search Console and a service account with read access (one-time setup by the owner); the workflow then writes `search.json` |
| `robots.txt` at the root | Crawlers read only `https://saissaken.github.io/robots.txt`, which a project site can't serve. Fix: a custom domain, or a `saissaken.github.io` repository holding `robots.txt` with the sitemap |

## First run

2026-12-16, on a local build of the website and the GitHub API (the live site's first weekly run
replaces it): **83 of 100**, with 30 of 41 metrics measured. Website and docs 99, privacy 100,
accessibility 94, delivery 85, code quality 85, app performance 76, search and answer engines
75, community 33. Biggest gaps: no `robots.txt` at the site's root, launch time and opening a
page on the CI Mac, no stars or outside contributors yet.

## Changes

| Date | Change | Why |
|---|---|---|
| 2026-12-16 | Version 1: 41 metrics in 9 areas | First scorecard |
