# Koru scorecard, 2026-12-16

**Total: 73.8/100** (mean of the areas; each area is the weighted mean of its measured metrics).

| Area | Score | Measured |
|---|---:|---:|
| App performance | 75.9 | 5 of 9 |
| Code quality | 89.3 | 1 of 2 |
| Security | 65.0 | 3 of 3 |
| Privacy | 100.0 | 2 of 2 |
| Accessibility and UX | 36.7 | 3 of 4 |
| Website and docs | 98.9 | 7 of 7 |
| Search and answer engines | 75.0 | 3 of 6 |
| Delivery speed | 89.1 | 4 of 4 |
| Community and reach | 34.5 | 3 of 4 |

## Chase next

Biggest gain in the total if it reached its target:

1. **Website WCAG 2.2 AA problems (axe, serious or critical elements)**: 95, target 0 (+5.3 total)
1. **OpenSSF Scorecard**: 4.8/10, target 9/10 (+3.9 total)
1. **robots.txt at the site's root**: no, target yes (+2.8 total)
1. **GitHub stars**: 0, target 5,000 (+2.8 total)
1. **People who contributed (not bots)**: 1, target 50 (+2.3 total)

## App performance

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Speedometer 3.1, Koru vs Safari | not measured | 100% | — |
| JetStream 3, Koru vs Safari | not measured | 100% | — |
| MotionMark 1.3.1, Koru vs Safari | not measured | 100% | — |
| Memory with 40 tabs, Koru vs Safari | not measured | 100% | — |
| Cold launch to interactive (CI Mac) | 2,037 ms | 400 ms | 37 |
| Typing in ⌘T, per keystroke (CI Mac) | 2.7 ms | 4 ms | 100 |
| ⌘T, address, Enter, to loaded (CI Mac) | 620 ms | 150 ms | 44.7 |
| Switch tab (CI Mac) | 16.7 ms | 16 ms | 97.9 |
| Memory at launch (CI Mac) | 47.1 MB | 120 MB | 100 |

## Code quality

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Architecture score | not measured | 100/100 | — |
| Main's CI runs that passed, last 7 days | 96.8% | 100% | 89.3 |

## Security

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| OpenSSF Scorecard | 4.8/10 | 9/10 | 30 |
| Open code scanning alerts | 0 | 0 | 100 |
| Secret scan (gitleaks) on main, last run | yes | yes | 100 |

## Privacy

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Every entitlement and contacted host has a reason | yes | yes | 100 |
| Third-party hosts the website contacts | 0 | 0 | 100 |

## Accessibility and UX

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Website WCAG 2.2 AA problems (axe, serious or critical elements) | 95 | 0 | 5 |
| Website Lighthouse accessibility, worst page | 100/100 | 100/100 | 100 |
| App UI scorecard, average (reviewed, not automated) | 6.5/10 | 9/10 | 36.7 |
| UI strings translated, all languages | not measured | 100% | — |

## Website and docs

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Lighthouse performance on phones, worst page | 100/100 | 100/100 | 100 |
| Lighthouse performance on desktop, worst page | 100/100 | 100/100 | 100 |
| Lighthouse best practices, worst page | 100/100 | 100/100 | 100 |
| Page-screens where nothing sticks out sideways (iPhone, iPad, MacBook, desktop) | 100% | 100% | 100 |
| Pages with text under 12 px on an iPhone | 2 | 0 | 90 |
| Script errors and failed requests | 0 | 0 | 100 |
| Broken links inside the site | 0 | 0 | 100 |

## Search and answer engines

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Lighthouse SEO, worst page | 100/100 | 100/100 | 100 |
| SEO check: what search and answer engines read, every page | 100/100 | 100/100 | 100 |
| robots.txt at the site's root | no | yes | 0 |
| AI answers that name Koru, unbranded questions | not measured | 50% | — |
| AI answers that cite Koru's site, unbranded questions | not measured | 30% | — |
| Clicks from Google Search, last 7 days | not measured | 1,000 | — |

## Delivery speed

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| Pull request opened to merged, median, last 7 days | 17 min | 30 min | 100 |
| CI on a pull request, median wall time | 0.2 min | 8 min | 100 |
| Pull requests open more than 2 hours | 6 | 0 | 60 |
| Builds released, last 7 days | 12 | 14 | 85.7 |

## Community and reach

| Metric | Value | Target | Score |
|---|---:|---:|---:|
| GitHub stars | 0 | 5,000 | 0 |
| Downloads of the latest 20 releases | 254 | 10,000 | 60.2 |
| People who contributed (not bots) | 1 | 50 | 17.6 |
| Issue opened to first reply, median, last 30 days | not measured | 4 h | — |

## Not measured this time

- Search Console: no report
- AI visibility: ValueError: no answers yet (no engine keys)
