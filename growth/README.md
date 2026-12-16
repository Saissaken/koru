# Visibility benchmark

Does anyone find Koru? Every Monday `.github/workflows/visibility.yml` measures it the same way,
so a change in the numbers means a change in the world, not in how we looked.

## What it measures

| Metric | Source | Needs |
|---|---|---|
| **Koru named** in AI answers to browser questions that don't name it | Claude, ChatGPT, Perplexity, Gemini APIs with web search | That engine's API key as a repository secret |
| **Our site or repo cited** in those answers | Same answers | Same |
| **Share of voice**: Koru's mentions out of all browser mentions | Same answers | Same |
| Median position of Koru in the answer when named (noisy; secondary) | Same answers | Same |
| Koru named when the question does name it (branded control) | Same answers | Same |
| SEO check score of the built site | `website/scripts/seo-check.mjs` | Nothing |
| GitHub stars, forks, watchers | GitHub API | Nothing |

Google Search Console and Bing Webmaster Tools (impressions, clicks, average position, Bing's
AI citations report) join once the site is verified there; see [docs/GROWTH.md](../docs/GROWTH.md).

## Why it is unbiased

- **Frozen prompts** (`prompts.json`): 32 questions in 8 intents people actually ask, written
  before any result was seen, none naming Koru, plus 4 branded controls reported apart. A
  prompt is never edited in place; a new set gets a new `version`, and weeks are compared only
  within one version.
- **No steering:** the question goes in alone, with no system prompt, as anyone would ask it.
  Web search is on, as in the apps people use.
- **Pinned models** (`scripts/visibility/engines.py`); Gemini uses the free tier's current Flash alias. The model that answered is recorded each week (`answered_by`), so a change shows.
- **Repeated runs:** AI answers vary a lot from run to run, so each prompt is asked 3 times on
  each engine, and rates come with 95% Wilson intervals. A week counts as a change only when
  the intervals don't overlap (`score.changed`); anything else is reported as noise.
- **Fixed counting:** brand names are matched with the patterns in `brands.json`, the same for
  every browser, tested in `scripts/visibility/test_score.py`. Every raw answer is kept, so any
  week can be re-scored or audited.

## Where results are

On the `metrics` branch: `visibility/history.jsonl` (one line a week) and
`visibility/<date>/` with `answers.jsonl`, `summary.json` and `report.md`. Each run's report is
also on its workflow run page.

## Running it

```sh
python3 -m unittest discover -s scripts/visibility       # scoring tests
python3 scripts/visibility/run.py --out /tmp/v --dry-run # the whole pipeline, canned answers
ANTHROPIC_API_KEY=… python3 scripts/visibility/run.py --out /tmp/v --engines claude --runs 1
```

Cost: 36 prompts × 3 runs = 108 answers per engine a week. Roughly $1–4 per engine a week
for search, plus tokens; check each provider's current prices.
