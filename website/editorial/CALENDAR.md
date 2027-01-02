# Journal calendar

One post a day, written and published by the daily routine ([ROUTINE.md](ROUTINE.md)). The plan
is a starting point, not a script: every morning the routine checks the news first, and a
relevant story can replace the day's post or add a second one.

## Weekly rhythm

| Day | Kind | What |
|---|---|---|
| Mon | `weekly` | This week in Koru: what shipped in the last seven days, from `RELEASE_NOTES.md`. Nothing shipped → a guide instead. |
| Tue | `guide` | How to do one thing in Koru, step by step, with the commands. |
| Wed | `timely` | The week's most relevant news for our readers, and the honest link to Koru. |
| Thu | `engineering` | How Koru is built: WebKit, Swift, performance, open source, agents. |
| Fri | `compare` | One-against-one comparison or a switching guide. |
| Sat | `tip` | One short tip, 300 words. |
| Sun | `timely` | A calm essay on something people are talking about this week. |

`timely` rows carry a fallback: if no story passes the bar in [VOICE.md](VOICE.md), the routine
writes the fallback.

## Status

`planned` → `published` (with the file name) or `skipped` (with why). The routine updates this
column in the same pull request as the post. When fewer than 7 `planned` rows are left, it adds
the next 30 days below, following the rhythm, the audience in [AUDIENCE.md](AUDIENCE.md) and
what was in the news, and never repeating a published topic.

## December 16, 2026 to January 15, 2027

| Date | Kind | Working title | Angle and sources | Status |
|---|---|---|---|---|
| 2026-12-16 | `timely` | Safari vertical tabs: enough to replace Arc? | News: macOS 27.3 shipped Safari vertical tabs, Adaptive Dark Mode and Siri tab control (9to5Mac, TechRadar); what it covers for people leaving Arc | published: safari-vertical-tabs-arc.md |
| 2026-12-17 | `timely` | Arc stops working in five days: what to save tonight | Export checklist (spaces, pinned tabs, passwords, Boosts); TechCrunch and The Browser Company's notice; what Koru imports today and what it doesn't | published: arc-export-checklist.md |
| 2026-12-18 | `compare` | Arc alternatives for Mac, compared honestly | Zen, Dia, Safari, Chrome, Helium, Koru: one line each on who it fits; links to the 1v1 posts | published: arc-alternatives-mac.md |
| 2026-12-19 | `tip` | Ten things to type into ⌘T | Commands from `docs/COMMANDS.md` that people miss | published: things-to-type-into-command-bar.md |
| 2026-12-20 | `timely` | Fallback: Why we built Koru on WebKit | Week's news on browsers or the web; fallback is the engine choice, its trade-offs (extensions, DRM) | published: why-koru-uses-webkit.md |
| 2026-12-21 | `weekly` | This week in Koru | `RELEASE_NOTES.md`, last seven days | published: this-week-in-koru-2026-12-21.md |
| 2026-12-22 | `timely` | Arc's last day | A thank-you to what Arc got right, what to do if you missed the export, where Koru fits and where it doesn't | published: arc-last-day.md |
| 2026-12-23 | `timely` | Fallback: Tabs that sleep | News of the week; fallback explains tab hibernation and when a tab wakes | published: tabs-that-sleep.md |
| 2026-12-24 | `engineering` | Every action is a command | Why the command bar, menus, MCP and the CLI share one list (`docs/COMMANDS.md`) | published: every-action-is-a-command.md |
| 2026-12-25 | `compare` | Koru vs Orion | Both WebKit on Mac; extensions, privacy, price; sources from Kagi's docs | published: koru-vs-orion.md |
| 2026-12-26 | `tip` | Split view in one keystroke | `docs/features/split-view.md` | published: split-view-one-keystroke.md |
| 2026-12-27 | `timely` | Fallback: A year of new browsers | Week's news; fallback looks back at 2026 (Arc's end, AI browsers, Atlas closing), sourced | published: browsers-in-2026.md |
| 2026-12-28 | `weekly` | This week in Koru | `RELEASE_NOTES.md` | published: this-week-in-koru-2026-12-28.md |
| 2026-12-29 | `guide` | Keep work and home apart with profiles | `docs/features/profiles.md` | published: work-and-home-profiles.md |
| 2026-12-30 | `timely` | Fallback: What "no telemetry" means in Koru | News of the week; fallback walks through `docs/PRIVACY.md` and how to check it yourself | published: what-no-telemetry-means.md |
| 2026-12-31 | `engineering` | Koru's roadmap for 2027 | `docs/BACKLOG.md`, in plain words, with what is uncertain | published: koru-roadmap-2027.md |
| 2027-01-01 | `compare` | Koru vs Firefox on a Mac | Engine, extensions, privacy defaults, sync; Mozilla sources | published: koru-vs-firefox.md |
| 2027-01-02 | `tip` | A New Year tab cleanup | Close duplicates, sleep old tabs, favorites; real commands only | published: new-year-tab-cleanup.md |
| 2027-01-03 | `timely` | Fallback: The browser as an agent's tool | News on AI agents and browsers; fallback is how MCP in Koru works and what it can't do | planned |
| 2027-01-04 | `weekly` | This week in Koru | `RELEASE_NOTES.md` | planned |
| 2027-01-05 | `guide` | Let Claude or another agent drive Koru | Agents (MCP) section; setup steps; what an agent can see | planned |
| 2027-01-06 | `timely` | Fallback: Ad blocking on WebKit | Week's news; fallback explains content blockers and their limits vs uBlock Origin | planned |
| 2027-01-07 | `engineering` | How we keep Koru fast | `docs/PERFORMANCE.md`: benchmarks on every change, the build fails when a flow gets slower | planned |
| 2027-01-08 | `compare` | Koru vs Brave | Chromium vs WebKit, built-in blocking, crypto features we don't have; Brave sources | planned |
| 2027-01-09 | `tip` | Script your browser with `koru` | Three useful command-line snippets | planned |
| 2027-01-10 | `timely` | Fallback: Cookie banners, quietly | News on privacy or regulation; fallback explains Koru's cookie banner handling and where it fails | planned |
| 2027-01-11 | `weekly` | This week in Koru | `RELEASE_NOTES.md` | planned |
| 2027-01-12 | `guide` | Watched pages: let the browser check for you | Watched pages section | planned |
| 2027-01-13 | `timely` | Fallback: Dark pages that don't break sites | Week's news; fallback is Dark pages and its trade-offs | planned |
| 2027-01-14 | `engineering` | Open source from day one | How Koru is built in public: CI, security checks, release notes, nightly and stable | planned |
| 2027-01-15 | `compare` | Koru vs Vivaldi | Power-user features both have, where Vivaldi does more; Vivaldi sources | planned |
