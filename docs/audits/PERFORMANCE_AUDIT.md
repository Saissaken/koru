# Performance, memory and energy audit

December 2026. Written as a rival browser's performance team would read Koru: what makes it
slower, heavier or hungrier for battery than Safari, Arc, Chrome or Orion, and what we would
attack first. Ranked by impact on a real person: how often the cost is paid, and whether it
grows with the number of tabs.

Measurements come from the CI benchmarks in [../PERFORMANCE.md](../PERFORMANCE.md) (Debug build,
shared macOS 26 runners) and from reading the code. Numbers marked "estimate" were not measured.
The new-tab regression (cookie banners in every frame) is owned by the architecture thread and
PR 53; it's listed here so the ranking is complete.

Status: **Fixed** (merged), **In PR** (open, named), **Planned** (next PRs), **Open**.

## Summary

| # | Finding | Area | Impact | Status |
|---|---|---|---|---|
| P1 | Cookie-banner script (860 KB, 776 KB of it rules) parsed in every frame of every page | Scripts | High | Fixed (#53) |
| P2 | Every page progress tick rewrites `tabs`, `pageStates`, history and schedules a save; the whole sidebar and window layout re-run | Main thread, energy | High | Fixed (#75; per-tab page model, AR-05) |
| P3 | Session save encodes every tab's back-forward data (up to 512 KB each) on the main thread about 1 s after any change | Main thread, energy | High | Fixed (#76) |
| P4 | No memory-pressure response and no cap on awake tabs | Memory | High | Fixed (#75) |
| P5 | Typing in ⌘T is ~9 ms a keystroke with 500 tabs (budget 4 ms) | Main thread | High | Fixed (#61) |
| P6 | Sidebar is O(tabs²) per render and not lazy | Main thread, 100+ tabs | High | Fixed (#162, #167) |
| P7 | Agents' tabs stay unthrottled for life; popups inherit it | Energy | Med-high | Fixed (#161) |
| P8 | Every command run writes the observed `agent` state, which re-renders the sidebar | Main thread | Med-high | Fixed (#75) |
| P9 | Dark Reader (362 KB, not minified) injected into every page, even in Light Mode | Scripts | Med-high | Fixed (#157) |
| P10 | Features installed twice at launch; the first page can load before scripts and block rules | Launch, correctness | Medium | Fixed (#156) |
| P11 | Favicons read from disk inside view bodies, kept full size, one global version invalidates all | Main thread, memory | Medium | Fixed (#143 and later; benchmark `app.launch.restore50.iconsShown`) |
| P12 | Hibernation pass: 60 s timer with no tolerance, one serial IPC per awake tab before choosing | Energy | Medium | Fixed (#75) |
| P13 | `AgentStatusBar` `TimelineView` wakes every 2 s for the life of the app | Energy | Medium | Fixed (#75) |
| P14 | No occlusion or inactive handling for Koru's own timers and animations | Energy | Medium | Fixed (#369) |
| P15 | Launch decodes all tab histories and 5,000 history entries synchronously before the first window | Launch | Medium | Fixed (#76: tab histories lazy; History.json read in the background) |
| P16 | Web content process memory isn't measured, so hibernation's saving is unknown | Measurement | Medium | Fixed (#333) |
| P17 | Agent frame script runs in a third content world in every frame, for every user | Scripts | Medium | Fixed (#375: no agents' world on page load) |
| P18 | Download progress updates the model at KVO rate | Main thread | Med-low | Fixed (#367) |
| P19 | Ad blocker reads and slices lists on main; allowing one site recompiles every chunk | Main thread | Med-low | Fixed (#376: all list work off main; the recompile stays, WebKit needs it) |
| P20 | Separate glass shapes with no `GlassEffectContainer`; behind-window material under an opaque page | GPU, energy | Low-med | Partly (glass grouped; the behind-window material is left) |
| P21 | Spinners animate in hidden tab rows; window-wide `mouseMoved` monitor | Energy | Low | Fixed (#369) |
| P22 | Release binary not stripped (`xcodebuild build`, no post-processing) | Size | Low-med | Fixed (#368) |
| P23 | Freezes only known a day later (MetricKit); no live detection | Main thread | Medium | Fixed (#101) |
| P24 | Pages may draw at 120 Hz on ProMotion displays: double the main-thread and GPU work on heavy pages | Energy | Low-med | Fixed (#104) |
| P25 | Sleeping a tab lost its `sessionStorage` (Microsoft 365 signs out) and typed, unsent text | Hibernation | High (correctness) | Fixed (#109) |

## Findings

### P1. Cookie-banner script in every frame (high)

`CookieBannersFeature.swift:46-53` injects Autoconsent at document start with
`forMainFrameOnly: false`. 860 KB of JavaScript, about 776 KB of inlined rules, is parsed and run
in every frame, iframes included, before the early "skip this site" checks run. Pages with ads and
embeds pay it many times. CI: new tab with a page 640 ms, 288 ms without cookie banners, 279 ms
with every feature off. Fix: inject only the engine and send each frame its matching rules from
Swift; skip excluded sites in Swift. Owner: architecture thread.

### P2. Page state churn (high)

`PageController` observes 7 KVO keys including `estimatedProgress` and publishes a new
`PageState` on each tick (dozens per load). `ProfileSession.pageDidChange` then, every tick:
writes `pageStates[id]` (one observed dictionary), assigns `tabs[i]` even when nothing changed
(`@Observable` doesn't compare), calls `history.record` (linear scan of 5,000 entries plus a
remove and an insert at 0) and schedules a save. Every reader of `tabs` re-runs: the sidebar
(all rows), the top row, the address pill, and `BrowserLayoutView.track()`, which re-applies the
window layout inside an animation group. A background tab whose title ticks (chat unread counts)
keeps this going forever.

Fix (round 1): the tab list is written, and the session saved, only when a tab's address or title
changed; history is recorded only when the address, title or loading state changed; the page state
is written only when it differs.
Next: a per-tab observable page model so one tab's progress redraws one row (AR-05).

### P3. Session save on the main thread (high at 100+ tabs)

`ProfileSession.saveNow` encodes Session.json and TabHistory.json (every tab's opaque WebKit
state, up to 512 KB each, base64 in pretty-printed JSON) and calls `interactionState` on every
awake page, synchronously, about 1 s after any change. With 100 tabs that can be several MB per
write. Fix: snapshot on main, encode and write on a background actor; one file per tab history,
written only when dirty; no pretty printing; load histories lazily on wake. This is AR-06.

### P4. Memory pressure and awake-tab cap (high)

Hibernation was time-only (15 min default, checked each minute). Opening 80 tabs in 10 minutes
kept 80 WebContent processes alive (an estimated 100-300 MB each), and macOS memory warnings were
ignored. Fix (round 1): a `DispatchSource` memory-pressure source. On a warning, tabs not on
screen that have been idle a minute go to sleep, least recently used first; on critical, every
tab not on screen and not busy. And a cap of 30 awake tabs per profile, least recently used
first. The choice is pure logic in `Hibernation`, tested on Linux.

### P5. Typing in ⌘T (high)

`core.commandBar.keystroke.500tabs.100commands` is 229 ms for 25 keystrokes on Linux CI, about
9 ms a key. Each keystroke folded (case and diacritics) every tab's title, host and address and
every command title again. Fixed in #61: each candidate is folded once per command bar open and
reused for every keystroke. CI: about 5.7× faster on Linux, `app.commandBar.keystroke` 2.7 → 0.45 ms.

### P6. Sidebar with many tabs (high)

`SidebarView` is a non-lazy `VStack` (for drag measuring). For every row it calls
`model.isFavorite`, a linear scan of tabs and then of favorites, so a render is O(tabs²); with
500 tabs about 250,000 comparisons, many times a second during loads (P2). Fix: precompute a
favorite-host set and agent-tab set once per render, `LazyVStack` with fixed row height for drop
math, `Equatable` rows.
Fixed: favorites and agent tabs are a set read once per render (#162), and the list is a
`LazyVStack` that fills in the places of rows a drag never measured (#167). Measured by
`core.sidebar.favoriteMarks.500tabs` and `core.sidebar.layout.500tabs`.

### P7. Agents' tabs unthrottled for life (med-high)

`openInBackground` creates agent pages with `inactiveSchedulingPolicy = .none`. It is never reset
when the agent stops, and `createWebViewWith` reuses the opener's configuration, so popups inherit
it. Tabs an agent left behind run timers and animations at full speed off screen until they sleep.
Fix: switch the live web view's preference back to `.suspend` when agent activity ends; fresh
configuration for user-opened popups; shorter hibernation for agent tabs.

### P8. Every command writes `agent` (med-high)

`BrowserModel+Commands.swift:22` runs `agent.keep(only:)` after every command, building an
O(tabs) set and assigning the observed `agent` struct even when nothing changed; the sidebar reads
`agent.tabs` in every row. Fix (round 1): only assign when the set actually shrinks.

### P9. Dark Reader always injected (med-high)

`DarkPagesFeature.swift:18-31` adds 362 KB of unminified Dark Reader to every main frame and
starts `DarkReader.auto`, even when the Mac is in Light Mode. CI: 379 ms vs 279 ms with features
off. Fix: install only while the appearance is dark (reinstall on change); bundle the minified
build; skip pages that already declare a dark `color-scheme`.

### P10. Features installed twice at launch (medium)

`session(for:)` starts an async `install`, then AdBlock's `restoreCompiled` calls
`reinstallFeatures()`, removing and re-adding every script in every profile and sending them to
every content process again. `install` awaits between removing and re-adding, so a page created in
that window has no scripts or block rules. Fix: look up compiled rule lists first, install once,
add or remove only the changed rule lists.
Fix (install once): `install(in:)` is synchronous, and `session(for:)` installs before it returns,
so the controller is never empty when a page is made. AdBlock no longer calls `reinstallFeatures()`
after restoring or compiling its lists: it adds the new lists to each profile's controller, then
removes only the old ones whose identifier is gone.

### P11. Favicons (medium)

`FaviconStore.image(for:)` does `NSImage(contentsOf:)` inside SwiftUI bodies (100+ sync reads in
the first sidebar pass after restore), keeps icons up to 512 px decoded in an unbounded dictionary,
and bumps one global `version` per arriving icon, redrawing every favicon. Fix: downsample to
32 px @2x once off main, `NSCache`, per-host observation.
Status: icons are decoded by the `IconDecoder` service to at most 64 px (#143); the disk cache is
read off the main thread, and each site's icon is observed on its own; memory keeps the icons of
the 500 sites used last (`RecentlyUsed`). The restore benchmark has 30 tabs from other sites with
their icon cached on disk; `app.launch.restore50.iconsShown` times the first 10 shown.

### P12. Hibernation pass (medium)

The loop slept exactly 60 s with no tolerance, and `hibernateIdleTabs` awaited
`requestMediaPlaybackState` for every awake page, one at a time, before choosing. Fix (round 1):
15 s tolerance so macOS can coalesce wakeups; ask only the candidates whether they're busy.

### P13. Agent status timeline (medium)

`AgentStatusBar` used `TimelineView(.periodic(by: 2))` for the life of the app, also with no agent,
the sidebar hidden or the app in the background. Fix (round 1): no timeline while idle; one
scheduled refresh when the "working" window ends.

### P14. No occlusion or inactive handling (medium)

Nothing observes `NSWindow.didChangeOcclusionState` or app activation. WebKit throttles hidden
pages itself, but Koru's own timers, spinners and SwiftUI updates keep going while the window is
hidden or on another Space. Fix: pause them while occluded or inactive.
Status: each window follows its occlusion state (`WindowChrome.isWindowVisible`); while it can't
be seen, favorites that load show their icon, not a spinner. Koru's other periodic work already
stops or waits: the freeze watchdog pauses while Koru is inactive (#101), the agent bar has no
timeline (#75); hibernation (60 s) and the CPU watch (15 s) keep running on purpose, with
tolerance, since they matter most while Koru is in the background.

### P15. Launch decodes everything (medium)

`ProfileSession.init` decodes TabHistory.json (all tabs' WebKit state) and History.json (5,000
entries) before the first window; they're only needed when a tab wakes and when ⌘T opens. CI cold
launch to first frame is 1.2 s (Debug), budget 400 ms. Fix: load both lazily or in the background.
Status: tab histories are read when a tab's page is created (#76); History.json is read off the
main thread after launch, and what needs all of it (agent search, clearing, saving, import) reads
it at once if it hasn't arrived. `app.launch.*` and `core.history.load.5000` measure it.

### P16. Web content memory not measured (medium)

`app.memory.*` counts only the app process (152 MB with 20 tabs, 144 MB with 19 asleep). The
saving from hibernation is in WebKit's content processes, which no metric reads. Fix: sum the
footprint of `com.apple.WebKit.WebContent` children from the CI job (outside the sandbox) after
`app.memory.20tabs` and `.hibernated`.
Status: measured (#333). With 20 tabs WebKit's processes hold 1614 MB resident, 95 MB
once 19 sleep (20 processes to 4).

### P17-P22 (lower)

- **P17.** The agent frame "hello" script (`PageFrames.swift:125`) runs in its own content world
  in every frame for every user. Install it only when agent access is on.
  Fixed another way, since ⌘T and the CLI read pages too (`page.read`, `page.snapshot`) and
  pages loaded before access is on must still work: the hello and the `page.network` buffer
  script run in the page signals' world, which every frame has anyway, so loading a page makes
  no agents' world. That world is made in a frame only when a tool runs there.
- **P18.** `DownloadManager` turns each `fractionCompleted` KVO tick into a model write. Throttle to
  about 4 Hz. Fixed: `DownloadProgressPace` lets about 4 reports a second through, before they reach
  the main thread; the first and the completing one always pass.
- **P19.** `AdBlockFeature.refreshLists` reads multi-MB lists and slices ~100k rules on main;
  allowing a site recompiles every chunk; each build compiles a throwaway probe list.
  Fixed: lists are read, converted, cut and encoded in one background task (`PreparedRuleLists`,
  tested on Linux); the probe list is compiled once per conversion, not on each site change.
  Allowing a site still compiles every list again: WebKit's ignore-previous-rules works only inside
  one list, so the allowed-sites rule must be in each.
- **P20.** 12 favorite tiles, the address pill and the profile switcher each have their own
  interactive `.glassEffect` with no `GlassEffectContainer`; a full-window behind-window material
  sits under an opaque page.
  Status: the favorite tiles and the controls at the bottom of the sidebar (the profile switcher
  among them) are each in one `glassContainer` (`GlassEffectContainer`) since #59; the address
  pill is a single shape, so a container wouldn't merge anything. Left: the behind-window material
  under the page, which needs a Mac to check how the gaps around the page card look without it.
- **P21.** A `ProgressView` spinner per loading tab animates even with the sidebar hidden; a
  window-wide `mouseMoved` monitor runs on every pointer move even with the sidebar visible.
  Fixed: tab rows no longer have spinners; a favorite's spinner turns only while the sidebar can be
  seen, and the `mouseMoved` monitor exists only while the sidebar is hidden.
- **P22.** `release.yml` runs `xcodebuild build`, so `STRIP_INSTALLED_PRODUCT` never applies.
  The scripts (1.2 MB raw) and Sparkle (estimate 3-4 MB) are most of the bundle.
  Fixed: `build-release.sh` builds with `DEPLOYMENT_POSTPROCESSING=YES`, so the binaries are
  stripped like an archive's, and its log prints the size of the app, its executable and the zip.

### P23. Live freeze detection (medium)

MetricKit delivers hang reports about a day later, so a freeze caused by a change can't be tied to
what the person did. Fix: `MainThreadWatchdog` pings the main thread about once a second (with
leeway, only while Koru is active); `HangDetector` turns a ping that waited 0.5 s or more into one
report per freeze, with the command that ran before it, a log line and a "Freeze" signpost.

### P24. Frame pacing on 120 Hz displays (low-med)

WebKit's "Prefer page rendering updates near 60 fps" feature keeps layout, paint and
`requestAnimationFrame` near 60 Hz while scrolling stays at 120 Hz in the app's process. Safari has
it on; in a `WKWebView` it's a private feature. Fix: `WebEngine.preferRenderingNear60FPS` turns it on
by name when present; the smoke test prints and checks its state.

## What already works

- Web views are created lazily; at restore only the selected tab gets one.
- One `WKUserContentController` and data store per profile; no process pool needed.
- Only visible web views are in the window, so WebKit throttles the rest (except P7).
- Hibernation removes the web view and drops the controller; no retain cycles found.
- Compiled content rule lists are looked up from the store at launch, not recompiled.
