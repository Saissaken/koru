# Performance

Koru has to feel instant. This file lists the flows people use most, the metric for each, the
budget it must meet, and how every pull request measures them. To make Koru faster, pick a
metric here, change the code, run the benchmark again, and repeat.

See also: [ARCHITECTURE.md](ARCHITECTURE.md), [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md), and
[BENCHMARKS.md](BENCHMARKS.md) for Koru against other browsers.

## Flows and metrics

Every metric is "lower is better". The **budget** is the goal on an Apple silicon Mac in a
Release build. CI checks for regressions against a **baseline** instead, because its machines
are slower; the app runs there in a Release build too.

| Flow | Metric | Measured by | Budget | Why it matters |
|---|---|---|---|---|
| Cold launch | `app.launch.toWindow`, `app.launch.toInteractive`; restoring 50 tabs `app.launch.restore50.toWindow`, `.toInteractive`, and 30 of them with icons cached on disk `.iconsShown` (the first 10 shown) | app | 300 ms, 400 ms | First impression, every login; most people come back to many tabs |
| ⌘T opens the command bar | `app.commandBar.open`, `core.commandBar.open.500tabs` | app, core | 16 ms (1 frame) | The main way to do anything |
| Typing in ⌘T | `app.commandBar.keystroke`, `core.commandBar.keystroke.500tabs.100commands`, `core.commandBar.autofill.5000pages` (per phrase of 25 keystrokes) | app, core | 4 ms a keystroke | Runs on every key; must fit inside a frame at 120 Hz |
| Natural-language command in ⌘T | `app.ask.toPlan`, `app.ask.planMiss` (wrong plans out of 15 English and Spanish requests) | app, only on Macs with Apple Intelligence | 1.5 s to a plan; 0 misses | Must feel quicker than doing it by hand, and never do the wrong thing |
| ⌘T, type an address, Enter | `app.commandBar.openURL.toLoaded` | app | 150 ms on a local page | The full "open something" flow |
| New tab with a page | `app.tab.new.toLoaded`, `.featuresOff`, `.without.<feature>`, `.sidebarHidden` | app | 150 ms local | The variants are diagnostics: the gap to the first says what all features, each feature and the sidebar add to every new tab |
| Load a page | `app.page.load`, `app.page.load.first` | app | 100 ms local; first one 300 ms | Browser overhead on top of the network |
| Scroll a long page | `app.scroll.framesDropped`, `app.scroll.hitchTime` (ms of hitches a second, the page's frames), `app.scroll.app.framesDropped` (the app's main thread, from a display link) | app | 0 dropped, under 5 ms/s | Scrolling is most of reading; Koru's page scripts listen to scroll events. No baseline until several CI runs agree |
| Switch tab | `app.tab.switch`, `core.tabs.switch.500tabs` | app, core | 16 ms | Done hundreds of times a day |
| Sidebar rows with many tabs | `core.sidebar.favoriteMarks.500tabs`, `core.sidebar.layout.500tabs` (folders grouped) | core | 1 ms | Run on every sidebar render, many times a second while pages load |
| Switch profile | `app.profile.switch` | app | 50 ms | ⌃1-9 must feel like switching tabs |
| Hibernate idle tabs | `app.tab.hibernate.20tabs`, `core.hibernation.pick.500tabs` | app, core | 50 ms | Runs every minute; must never hitch |
| Wake a sleeping tab | `app.tab.wake.toLoaded` | app | 300 ms local | The cost of saving memory |
| Memory | `app.memory.launch`, `app.memory.10tabs`, `app.memory.20tabs`, `app.memory.20tabs.hibernated`; WebKit's web content processes `app.memory.webContent.20tabs`, `.hibernated` | app | 120 MB at launch, +5 MB a tab | Many open tabs is the normal case; hibernation's saving is mostly in WebKit's processes |
| Session save and restore | `core.session.save.500tabs`, `core.session.save.500tabs.histories`, `core.session.load.500tabs`, `core.history.load.5000` | core | 5 ms | Saved after every change, read at launch |
| Tab bookkeeping | `core.tabs.openClose.500`, `core.addressInput.resolve.1000` | core | 5 ms | Scales with open tabs |
| Cookie banner rules for a frame | `core.cookieBanners.rules.mainFrame.15`, `core.cookieBanners.rules.frame.15`, `core.cookieBanners.rules.load` | core | 1 ms a frame (off the main thread); load 100 ms once | Every frame of every page asks for its rules before Autoconsent starts |
| Ad blocker lists | `core.adblock.convert.20k`, `core.adblock.encode.20k` | core | 250 ms, 100 ms (off the main thread) | Runs after each filter list update |
| ⌘T by meaning | `core.semantic.search.5000`, `core.semantic.blend`, `app.semantic.embedQuery` | core, app | 5 ms search off the main thread; 30 ms to read a query | Related pages must arrive within a beat of typing |
| Search by meaning quality | `app.semantic.recallMiss.<model>`, `app.semantic.shownMiss.<model>`, `app.semantic.falseRelated.<model>` (counts) | app | 0 misses of 25, 0 false of 10 | Fixed English and Spanish pages and queries (`SemanticEval.swift`); also prints raw, centered and other weightings, so the model and thresholds are picked from data |
| Work inside pages | `app.page.dom`, `app.page.script`, `app.page.frames20.toLoaded`, each also `.featuresOff` and `.without.<feature>` | app | Same with features on as off | Speedometer and JetStream run inside pages; Safari brings its own newer WebKit, so compare with a plain WKWebView (Speedometer gap, below) |
| Commands, MCP | `core.commands.validate.10000`, `core.commands.entries.100`, `core.mcp.toolsList.100` | core | 1 ms | Every ⌘T line, agent call and CLI call |
| On-device AI: prepare a page | `core.assistant.prepare.longPage` (cut a 100,000-character page into parts and pick the passages for a question) | core | 20 ms | Runs before every Summarize, Translate and Ask; the model's own time is Apple's and runs on the Neural Engine |

Quality metrics (search by meaning) count misses, in the `count` unit: a change of one is noise.

Memory is the app process's physical footprint, the number Activity Monitor shows, read after a
second idle as the lowest of three readings. It still varies by about 50% between CI runners, so
its gate (1.6×) only catches large leaks. WebKit's web content processes are counted apart
(`app.memory.webContent.*`): the sum of their resident memory, found through the pages that use
them (they are launchd's XPC services, not the app's children). The sandbox doesn't let the app
read their footprint, and resident memory counts shared libraries in every process, so the sum is
above Activity Monitor's; the drop after hibernation is the saving. The processes the sleeping tabs
used still count while they run, since WebKit may keep one for a while.

## How it's measured

**Core (`koru-bench`, Linux and Mac).** A release-mode executable in `Packages/BrowserCore`
times the pure logic with synthetic data: 500 tabs, a fixed catalog of 100 commands (so a new
feature's commands don't read as a regression), a 20,000-line filter list. Each benchmark runs 3 warm-up rounds, then 5 to 50 timed rounds; the median is
compared. CI passes the baseline to `run`, so a flow that looks slower is timed twice more and keeps
the middle of its three runs: a shared runner slows down for seconds after the calibration has already
run (main went red at +116% on unchanged code in December 2026), while a real regression is slow in
most runs. The daily core run is the 06:17 one only.

```sh
cd Packages/BrowserCore
swift run -c release koru-bench run --output /tmp/core.json
swift run -c release koru-bench compare /tmp/core.json ../../benchmarks/core-linux.json
```

**App (`-Benchmark YES`, macOS).** A Release build of the app (with the `DEBUG` condition, which
the benchmark runner needs) drives itself, the same way the smoke test
does: it opens pages from a small server on 127.0.0.1 (so the network adds no noise), opens ⌘T,
types, switches tabs and profiles, puts tabs to sleep and wakes them. A flow ends when the
change is on screen: one run loop turn, a display pass, another turn. Each sample is also an
`os_signpost` interval (subsystem `com.saissaken.koru`, category `Benchmark`), so a run can be
recorded with Instruments' Points of Interest and os_signpost instruments. It starts from a
clean install without the welcome tour, and waits for the ad blocker's first download and compile
before the flows: it stops with an error rather than measure a page behind the tour or next to
that compile. A failed list download only logs, so the run never depends on the internet. Each
page load also logs its phases (before WebKit starts the navigation, the page's own load event,
after it) and the longest the main thread didn't answer, so a slow `app.page.load` says where.
`benchmarks/app-macos.runner` names the runner image the baseline was measured on; CI warns when
a run uses another one.

```sh
Koru.app/Contents/MacOS/Koru -Benchmark YES -BenchmarkBaseline64 "$(base64 < benchmarks/app-macos.json)"
```

The app is sandboxed, so the baseline goes in as base64 and the report and summary are written to
the app's temporary folder, printed at the end as `BENCHMARK FILES: <folder>`.

A launch is one per process, so launch restoring 50 tabs takes a second one: the first run ends
with 50 tabs saved in its profile, and `-BenchmarkRestore YES` opens that storage, times its own
launch, adds it to the first run's report and compares the whole report. CI runs both.

```sh
Koru.app/Contents/MacOS/Koru -Benchmark YES -BenchmarkRestore YES -BenchmarkBaseline64 "$(base64 < benchmarks/app-macos.json)"
```

Both write the same JSON report (`PerformanceReport` in `BrowserCore/Performance.swift`).

## How CI checks it

- **Core benchmarks (Linux)** run on every push and pull request.
- **App benchmarks (macOS)** run in the "Build app (macOS)" job, after the smoke test, on main
  every day (pull requests skip them to keep macOS runners free for nightlies; dispatch CI with
  `inputs[full]=true` to run them on a branch, where they only warn because shared runners vary
  2-3×). The daily scheduled run fails on a regression. The tight gates are the core benchmarks on Linux.
- Each run also times a fixed workload (`*.calibration`). When the machine is slower than the one
  that made the baseline, timing baselines are scaled up by that factor (at most 3×); they're
  never scaled down.
- A flow **fails** when its median is more than its tolerance times the baseline (default 1.5×
  for core, 3× for the app because shared macOS runners vary about 2× even on a local page, or the
  `tolerance` set in the baseline file) *and* the difference is
  above the noise floor (0.5 ms, 8 MB).
- A flow that got faster by the same margin is marked "faster: update baseline". New flows are
  reported, never failed. Flows that disappear are listed.
- The table goes to the job summary, and the JSON report is uploaded as the `performance-core`
  or `performance-app` artifact.
- **New tabs on the CI Mac take ~200 ms or ~1 s at random**, with every feature off too. A
  spindump (2026-12-22, `newtab-stall.yml`) showed Koru's main thread waiting in SwiftUI's
  RenderBox for the window server to display a commit (`RBLayer display` →
  `SharedSurfaceGroup::wait_for_allocations` → `CAContext waitForCommitId:timeout:`): the
  runner is a virtual Mac whose covered window never displays, so each wait runs to its timeout.
  On a Mac with a screen the same wait lasts a frame. So `app.tab.new.toLoaded*` medians on CI
  carry up to 1 s of runner noise; compare their fastest samples, or the page's own phases in
  the "new tab parts" lines, not the medians of one variant against another.
- `newtab-stall.yml` (started by hand) runs only the page-load and new-tab flows
  (`-BenchmarkOnly newTab`) under spindump and prints Koru's main thread and WebKit's processes.

Baselines live in `benchmarks/core-linux.json` and `benchmarks/app-macos.json`. Update one in
the same PR as the change that moves it, with a sentence in the PR on why:

```sh
swift run -c release koru-bench baseline /tmp/core.json ../../benchmarks/core-linux.json
```

The same command works with an app report from the `performance-app` artifact. It keeps any
`tolerance` already set. Never raise a baseline to make a slower change pass without saying so.

## Chasing a metric

1. Pick the metric and read its current number in the latest CI summary.
2. Profile the flow: run `-Benchmark YES` under Instruments (Time Profiler plus os_signpost), or
   add a focused `koru-bench` case if the cost is in core.
3. Change one thing. Run the benchmark again and compare.
4. Keep the change only if the median moves past noise. Update the baseline in the same PR.

**Speedometer gap with Safari.** The `speed-bisect` label on a pull request (or Actions › Speed
bisect) builds that branch and runs Speedometer 3.1 three times per variant, each with some of
Koru's additions left out (`-SkipPageScripts <feature id>`, `koru` for Koru's own page scripts,
`all` for everything, see `PageScriptSkips.swift`), next to Safari on the same runner. A line
`Speed variants: none, all` in the PR description picks variants; `Speed controls: plain` adds
`PlainWebView` (scripts/browser-bench/plain-webview: one window, one WKWebView); `Speed diagnose: on`
adds screenshots and `sample` output to the log. What it found (December 2026, macOS 26 runners):
Safari doesn't run on the system WebKit apps get but on its own newer copy
(`/System/Cryptexes/App/.../StagedFrameworks/Safari`), and the plain WKWebView app scores about 85%
of Safari, so about 15 points of Koru's gap aren't Koru's. Koru scored about 90% of the plain app
with everything it adds on and about the same with everything off: page scripts, blocking rules and
WebKit settings each cost less than the noise (one run varies 15% or more). The rest is in the app
around the page, not in it: next to look at is the app's own 10% CPU during the suite. **Gate:**
on Saturdays the workflow runs Koru from main next to the plain app and fails under 80%.

## Known hot spots (first measurements, 2026-12)

App runs on macOS 26 CI runners, Debug build (baseline from the third run): typing in ⌘T 2.7 ms a
keystroke with 30 tabs, tab switch 17 ms, ⌘T open 19 ms, profile switch 36 ms, page load 64 ms,
wake a tab 460 ms, 47 MB a second after launch. Runners differ by up to 2× (`app.calibration` 28 to 52 ms).

- **Runner image macos-26 20261215 (2026-12-17):** every page load went from 64 ms to about
  980 ms and memory after launch from 47 to about 100 MB, with no code change: main from
  2026-12-16 measures the same on the new image. The page itself loads in about 45 ms; the rest is
  the app's main thread waiting for the window server to take a frame (`CAContext
  waitForCommitId`, seen with `sample`), up to about a second. Features, search by meaning, the
  sidebar and the loading bar don't change it. Baselines moved to the new image (PR 263).

- **New tab with a page** went from about 310 to 770 ms on CI as main gained per-page features
  (cookie banners, agent page tools) and a heavier sidebar. Part of it: a new tab's web view was
  created only when the window next laid out the tab, so every UI update delayed the load. It's
  created at once now. First diagnostic run (2026-12-16): 645 ms, 323 ms with features off, 624 ms
  with the sidebar hidden, so features cost about half of every new tab; `.without.<feature>` names
  which. The second run named it: without cookie banners 288 ms, with every feature off 279 ms.
  Autoconsent's 860 KB script carried 727 KB of rules for every site, parsed and filtered in every
  frame. Now the script is 134 KB and each frame asks Koru for its own rules (`CookieBannerRules`,
  filtered in Swift off the main thread): the generic ones plus its site's for a main frame, the
  handful that run in frames for the rest. Autoconsent also slowed DOM work inside pages
  (`app.page.dom` 175 ms, 148 ms without cookie banners); compare the two after this change.
  Per-frame rules didn't move the new-tab cost (616 ms, 282 ms without cookie banners on
  2026-12-16), so parsing wasn't it. Next suspect, fixed 2026-12-22: Autoconsent hides every
  rule's prehide selectors with one stylesheet until it's done, and 168 of the generic ones are
  `:has()` selectors, which WebKit re-checks on every DOM change. Generic rules no longer prehide
  with `:has()` (site rules keep theirs). Compare `app.tab.new.toLoaded` and `app.page.dom` with
  their `.without.cookie-banners` runs.
  Where the rest goes (`new tab parts`, two full runs 2026-12-22, Debug and Release): Koru's own
  main thread parts are about 10 ms a tab (web view 5-17 ms, page state, configuration and
  features under 1 ms), and the run loop's update, layout, display and commit under 1 ms a tab.
  The page loads in 40-180 ms. The time is before navigation: 300-1000 ms median, while WebKit
  starts the tab's web content process (one a tab), with the main thread stalled up to 0.9 s
  outside Koru's code and outside the run loop's display work. It is the same with every feature
  off or the sidebar hidden, so the `.without.<feature>` swing (370 to 1140 ms) is that stall.
- **Typing in ⌘T** cost about 9 ms a keystroke with 500 tabs, because every keystroke re-folded
  (case and diacritics) every tab's title, host and address and every command title. Since
  2026-12-16 the bar folds that text once, on the first typed key after it opens
  (`CommandBarIndex`), and folds again only when tabs or history change while it's open. Linux CI
  went from 335.6 ms to 45.5 ms for 25 keystrokes, index build included (about 1.8 ms a keystroke).
  Next, if needed: stop scoring once the top results can't change. Budget: 4 ms.
- **Hibernation frees little in the app process**: 152 MB with 20 loaded tabs, 144 MB after 19
  hibernate (`app.memory.20tabs.hibernated`, 3 runs between 141 and 208 MB). Most of a tab's memory
  is in WebKit's content processes: `app.memory.webContent.20tabs` and `.hibernated` show the real
  saving. First CI run (2026-12-22): 1614 MB resident with 20 tabs, 95 MB once 19 sleep (20
  processes to 4). Hibernating 20 tabs took 527-807 ms on CI (5 daily runs), the main thread busy
  about 90% of it. `FlowTrace.hibernation` (signposts, category Hibernation; totals logged as
  `hibernation parts`) showed why: Koru's own work is about 10 ms; each tab's page went before the
  next tab's `sessionStorage` was read, so 19 redraws and web view releases ran between the reads
  (348 ms of reads). Since 2026-12-22 every read comes first, the pages go in one change and each
  web view is freed on its own main thread turn: 134 and 338 ms in 2 runs, longest stall 42 ms
  (was 43-99 ms). Baseline kept at 304 ms until more runs agree. Since the performance audit
  (`docs/audits/PERFORMANCE_AUDIT.md`) only the tabs about to sleep are asked whether they play sound,
  and memory pressure and a 30-awake-tab cap also put tabs to sleep.
- **Saving the session** used to run on the main thread about a second after any change: it
  read every awake page's history, encoded every tab's history (up to 512 KB each, base64 in
  pretty-printed JSON, several MB with 100 tabs) and wrote it all, and launch decoded the whole
  file. Since 2026-12-16 the main thread only encodes the tab list (compact JSON) and the
  histories of pages that changed, and hands the bytes to `BackgroundFileWriter`, which writes off
  the main thread, one file a tab in `TabHistory/`. A tab's file is read when its page is created.
  Quitting flushes the writer. `core.session.save.500tabs` times encoding the tab list, and
  `core.session.save.500tabs.histories` times that whole main-thread part
  (500 tabs, 64 KB of history each, 20 changed); `core.history.load.5000` times reading
  History.json, which since P15 happens off the main thread after the first window is made.
- **Cold launch** to the first drawn frame is 1.2 s on CI (`app.launch.toInteractive`, Debug), and the
  first page load 1.7 s, most of it starting WebKit's processes. Budget: 400 ms and 300 ms.
- **Tab switch and ⌘T open** are about 20 ms on CI, just over one frame. Budget: 16 ms.
- **Ad blocker conversion** of 20,000 lines takes about 225 ms, so the full EasyList (about 80,000
  lines) is near 1 s. It must stay off the main thread.

## Gaps

- Cold launch is one sample per run, from an empty profile and restoring 50 tabs.
- Smoothness is measured only for scrolling, driven by the page's script (`window.scrollBy` once
  a frame); trackpad scrolling through wheel events and animations aren't yet.
- Signposts in the real flows: hibernation (category Hibernation) and making a tab's page
  (category NewTab: configuration, features, web view, page state), both `FlowTrace`, so anyone
  can record them in Instruments in daily use. The benchmark logs their totals after each new tab
  flow as `new tab parts`, with the run loop's update, layout, display and commit, and the page's
  own phases (before navigation, page load, after load). Other flows have only the benchmark's own.
