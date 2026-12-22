# Architecture review

## How reviews happen

A review runs **every 10 pull requests merged to `main`, or before a stable release**, whichever
comes first. The thread that owns `main` starts it. A review:

1. Reads the code changed since the last review against [ARCHITECTURE.md](ARCHITECTURE.md) and
   the rules in `CLAUDE.md`: layering, "everything is a command", core logic with tests.
2. Updates the findings below: closes fixed ones, adds new ones with an ID, a priority and evidence.
3. Reads the CI reports: SwiftLint (`.swiftlint.yml`), duplicated code (`.jscpd.json`) and the
   benchmark tables ([PERFORMANCE.md](PERFORMANCE.md)). Any limit the code now beats is lowered.
4. Moves the next refactor from section 4 into [BACKLOG.md](BACKLOG.md) when no open PR touches its files.
5. Records itself in the log below.

Between reviews, CI keeps the floor: lint and duplication fail the build, and benchmarks fail on
regressions.

| Date | Commit | PRs since last | Notes |
|---|---|---|---|
| 2026-12-16 | `fce8132` | first | 26 findings, 16 duplications, CI checks added |

## Review of 2026-12-16

Reading audit of `main` (about 9,300 lines of Swift under `App/` and `Packages/`). Nothing was compiled or run.
Line numbers are for the files as they are on `main` now. **Hot** means the fix touches files that open PRs are editing
(`BuiltInCommands.swift`, `BrowserModel*.swift`, `SettingsView.swift`, `BrowserLayoutView.swift`,
`BrowserWindowController.swift`, `SidebarView.swift`, `CommandBarView.swift`, `docs/COMMANDS.md`, `RELEASE_NOTES.md`).

## 1. Verdict

**Solid.** The layering holds up and SwiftPM enforces it. `BrowserCore` really is Foundation-only, and feature targets
can't see `BrowserUI`. The pure value types (`TabList`, `ProfileList`, `CommandCatalog`, `MCPServer`,
`FilterListConverter`, `PageAction`) are small and tested on Linux. Commands have one validated entry point, `run(_:)`, and
MCP and the CLI are thin layers over that catalog. Agent isolation (background tabs, a profile of their own, pause,
per-app tokens, loopback only) is designed in, not added later. Swift 6 strict concurrency with `@MainActor` everywhere is
consistent.

**Will not scale.** (1) The command system is declared in one place but *implemented* in up to seven: adding a command
touches 4 hot files, and nothing checks that a declared command has an implementation. (2) Every user command has an agent
twin written by hand. (3) The "everything is a command" rule is already broken by views in four places. (4) Observation is
coarse: every page-load progress tick rebuilds the window's constraints and re-renders the whole sidebar. (5) One window,
with UI state stored on the model. (6) The persistence layer can quietly drop all tabs or orphan profiles. (7) The FeatureKit
extension points that ARCHITECTURE.md promises mostly don't exist. (8) There is no localization pipeline, although the
code calls `String(localized:)` 69 times.

## 2. Findings

| ID | P | Area | Finding | Evidence | Recommendation | Size | Hot |
|---|---|---|---|---|---|---|---|
| AR-01 | P0 | Commands | One command lives in up to 7 places: ID and descriptor, the `runBuiltIn` switch *or* a `handle()` closure registered by the app or window *or* `feature.run`, the agent twin, the `commandEntries` choice switch, the MCP read-only set, and a menu item plus an `@objc` selector for its shortcut. The switch ends in `default: throw unavailable`, so a declared command with no implementation only fails at runtime. Feature commands must be declared in core. | BuiltInCommands.swift:3-70,74-219; BrowserModel+Commands.swift:20-31,41-176,173-174,182-217; BrowserModel+Agents.swift:11-61; BrowserApplication.swift:109-129; BrowserWindowController.swift:84-91; MCP.swift:80,157; MainMenu.swift:24-102 | `CommandSpec` = descriptor + `run(ctx)` + `choices(ctx)?` + agent policy + shortcut, in one file per domain (`TabCommands.swift`…). The catalog is the list of specs, and a launch assert (plus a smoke check) confirms every descriptor has a runner. See §4. | L | yes |
| AR-02 | P0 | Commands/agents | `runForAgent` copies 15 cases of `runBuiltIn` with a different session and default tab. Each new tab or page command has to be written twice, and the two copies already differ (user `page.read` uses the selection, agent uses the focus). | BrowserModel+Agents.swift:14-56 vs BrowserModel+Commands.swift:44-68,144-148; repeated `string("id").map{tabID}` ?? default at Agents:27,40,43, Commands:145,148 | `CommandContext {session, defaultTab(), source, mayChangeSelection}` resolved once in `run`; one implementation per command. | M | yes |
| AR-03 | P0 | Rule: everything is a command | Views and actions skip commands. Back, forward, reload and stop call `PageController` directly, and stop has no command at all. ⌘1-9, ⌃1-9 and ⌘L skip commands. Settings writes to `model.settings` and profiles directly, and profile rename, change symbol, delete profile and revoke one agent have no command. TabRow "Copy Link" and the sidebar favorite toggle re-implement commands. | SidebarView.swift:55-60,24-30; BrowserWindowController.swift:61,71,79; SettingsView.swift:99-165,244,251-274,337; TabRow.swift:56-60 | Add `page.stop`, `tabs.select position=`, `profiles.switch position=`, `profiles.rename/delete/setSymbol`, `agents.revoke`. Views call `model.perform`. Add a test that greps BrowserUI views for `selectedPage?.` and direct writes to `model.settings`. | M | yes |
| AR-04 | P1 | Localization | There is no `.xcstrings` file in the repo, and neither Package.swift sets `defaultLocalization`. `String(localized:)` in packages without `bundle: .module` looks up the main bundle. Menu and command titles go through runtime `String.LocalizationValue(var)`, which Xcode can't extract. Descriptor titles are English data in core. | Packages/BrowserKit/Package.swift:5-32; MainMenu.swift:105,119; CommandBarView.swift:137,144; BuiltInCommands.swift:76-218 | Add `defaultLocalization: "en"`, one catalog per target and a `L("…")` helper with `bundle: .module`. A test writes every descriptor title into the catalog as a key. | M | partly |
| AR-05 | P1 | Performance/observation | Every KVO tick (`estimatedProgress` too) leads to `pageStates[id]=`, `tabs.update` and `scheduleSave` (a new Task). `track()` reads all of `settings` and `tabs`, so each tick re-runs `applyLayout`: constraints off and on, plus an animated `layoutSubtreeIfNeeded`. Sidebar rows recompute favorites, agent and state data for every tab. A single `version` counter makes every favicon view refresh when any icon arrives. | ProfileSession.swift:69-79; BrowserLayoutView.swift:74-83,85-122; SidebarView.swift:15-31; FaviconStore.swift:11,21,54 | Separate tracking scopes for layout, visible pages and the command bar. Write the tab only when its URL or title changes, and keep progress out of `TabList`. Give each tab an `@Observable` row model. Track favicons per host. | M | yes |
| AR-06 | P1 | Persistence | Profiles, settings, agent tokens and the library are written synchronously in `didSet`, without debounce, and every error is swallowed by `try?` (63 of them, no logger anywhere). An unreadable `Profiles.json` is set aside, then a fresh list is saved over it, which orphans every `Profiles/<uuid>` folder and data store. `TabList`/`Tab`/`AgentAccess` decode strictly, so one new field or one bad tab drops the whole session or revokes every agent. Files carry no schema version. | BrowserModel.swift:13,18,33,58-63; ProfileSession.swift:17,186; JSONFileStore.swift:12-33; TabList.swift:17-22; Agents.swift:76-79 | A `PersistenceCoordinator` actor that debounces, encodes and writes off the main thread, and flushes on quit. Add `schemaVersion` and lossy per-element decoding. Log every set-aside with `os.Logger`. Never write a new default over a set-aside file at launch; rebuild from the profile folders instead. | M | partly |
| AR-07 | P1 | Concurrency | `install` empties the controller and then awaits each feature. It is started from unstructured Tasks (features toggled, session created, import, and AdBlock's `reinstallFeatures` after a compile), so two installs can interleave at the awaits and leave scripts or rule lists duplicated or missing. Each install also re-adds Dark Reader's full source. | ProfileSession.swift:161-165; BrowserModel.swift:81-86,144,228; AdBlockFeature.swift:139,208 | Serialize per session: keep an `installTask`, cancel or chain it, gather scripts and lists first, then swap them in one synchronous step. | S | no |
| AR-08 | P1 | Windows | The app has one `windowController`. The command bar, What's New and the active profile live on the shared model, and `FeatureHost.currentURL` means "the active profile's selection". A second window, or a window per profile, means reworking the model. | BrowserApplication.swift:10,131-136; BrowserModel.swift:25,37,155-163,365 | Per-window `WindowState` (shown profile, command bar, focus). The model keeps only shared state. See §4. | L | yes |
| AR-09 | P1 | BrowserModel size | About 945 lines over 5 files, with roughly 10 jobs: 4 stores, profiles, session registry, feature host, hibernation timer, dispatch, agent policy, command bar state, What's New, favorites facade. About 25 methods just pass through to `ProfileSession`. `ProfileSession.tabs` is `public var`, so callers must remember `scheduleSave()`, and some forget it (`selectAdjacent`, `select(position:)`). | BrowserModel.swift:236-301,266-267; ProfileSession.swift:14,189-196 | Make `tabs` `private(set)` and save from `didSet`. Split into `ProfileStore`, `CommandRouter`, `AgentController` and `WindowState`. See §4. | L | yes |
| AR-10 | P1 | FeatureKit vs docs | Of the documented extension points, `settings`, `events`, `navigationPolicy` and `sidebar.sections` don't exist. Features get the raw shared `WKUserContentController` and can remove other features' scripts. `id` is an instance property, not `static`. Feature commands must sit in core, and `MCPServer` copies the catalog at init. Storage is global `Features/<id>`, while the docs say per profile. `SettingsPane` is a closed enum in core. | BrowserFeature.swift:11-54; BuiltInCommands.swift:66-67,209-215; AgentServer.swift:20; BrowserModel.swift:371-375; SettingsPane.swift:4-12; ARCHITECTURE.md "How a feature plugs in", "Data" | `FeatureContext` with `addUserScript(world:)`, `addRuleList`, `commands: [CommandSpec]`, `settingsSection`, `events: AsyncStream<BrowserEvent>` and `storage(profile:)`. Until then, correct ARCHITECTURE.md. | M | partly |
| AR-11 | P1 | Layering | Feature logic lives in core: `ContentBlocking.swift` is 641 lines, including `AdBlockSites` and `FilterListSource`, and the adblock IDs are in `BuiltInCommands`. If AdBlock is removed, MCP still lists `adblock_*` tools that fail. | ContentBlocking.swift:72-87,563-641; BuiltInCommands.swift:66-67,209-215 | Move it to a Foundation-only `AdBlockRules` target in the BrowserCore package, still tested on Linux. Its descriptors move to the feature (AR-10). | M | yes |
| AR-12 | P1 | Testability | Logic that could be pure sits in BrowserUI: argument parsing (engine, minutes, channel, pane), choice lists, agent popup policy, building tab info and agent status, AdBlock's rebuild state machine, the release URL, host display, and the set of tabs protected from hibernation. | BrowserModel+Commands.swift:123-142,182-217; BrowserApplication.swift:111-115; BrowserModel+PageTools.swift:53-57; AdBlockFeature.swift:115-127; BrowserModel+WhatsNew.swift:13; AddressPill.swift:33-37; BrowserModel.swift:101-109 | Comes with AR-01: specs run against a `BrowserState` protocol from core, with a fake in Linux tests. | M | yes |
| AR-13 | P1 | Agent capabilities | Zoom and `favorites.toggle` are offered to agents (`availableToAgents` defaults to true) but always throw for them. The read-only hint comes from a side set plus a `.list` name heuristic. | BuiltInCommands.swift:98-103; BrowserModel+Agents.swift:37-38,53-54; MCP.swift:80,157 | A descriptor field `agentAccess: .none/.read/.write`. MCP reads that field and nothing else. | S | yes (flags) |
| AR-14 | P1 | Robustness/security | JS `alert`/`confirm` and the file panel fall back to app-modal `runModal()` when the tab has no window, so a page in an agent's background tab can block the whole app. There is no `prompt()` handler. Any local process can trigger the pairing `runModal`, with a name it chooses, again and again, and the text says "active profile" even when agents work in another one. | PageController.swift:283-318; AgentServer.swift:118-136 | For windowless pages, dismiss at once and report it to the agent. Allow one pairing request at a time, rate-limit them, show a sheet, and describe the actual agent profile. | S | no |
| AR-15 | P2 | WebEngine | When the web content process ends, the page always reloads, which can become a crash loop. Downloads are cancelled without any notice. | PageController.swift:251-262 | Reload at most once per minute, otherwise show an error state. Add a download stub that says so. | S | no |
| AR-16 | P2 | AdBlock | `ContentBlockerJSON.lists` is only used by tests. The feature re-implements chunking with its own `40_000`, so the tests cover code the app doesn't run. Toggling one site recompiles every list. | ContentBlocking.swift:526-540; AdBlockFeature.swift:178-209 | The feature calls one core `chunks(...)`. Measure compile time; cache the encoded blocking JSON so a site change re-encodes only the tail. | S | no |
| AR-17 | P2 | Page tools JS | 245 lines of JS sit in a Swift raw string, sent and parsed again on every call, with no lint. The text fallback reads `innerText` (which forces layout) for every element and its children, and the sort comparator recomputes text and labels on every comparison. | PageActions.swift:152-397,209-236; PageController.swift:82 | Move it to `Resources/page-actions.js` (`Bundle.module` works on Linux) and install it once in the agent world. Calls become `__koruAgent.run(input)`. Compute each element's haystack once and cap the scan. | M | no |
| AR-18 | P2 | Command bar | Suggestions are computed in `body`, so any observed change, page progress included, recomputes them. Each keystroke rebuilds every `CommandEntry` with `String(localized:)` and case-folds every title and URL. That is fine today and won't survive history. | CommandBarView.swift:33,36; BrowserModel+Commands.swift:182-217; CommandBarSearch.swift:48-103 | Snapshot entries and a pre-normalized index when the bar opens, and compute in `onChange(text)`. History search goes in core, indexed and off the main thread. | M | yes |
| AR-19 | P2 | SmokeTest | 471 lines in the shipping `BrowserUI` target (DEBUG only). One order-dependent chain: later checks rely on tab counts left by earlier ones. It needs the live internet: example.com, Google, and EasyList with a 180 s budget. | SmokeTest.swift:17-32,43-78,365-374,47,53,103 | A `SmokeTest/` folder or a Debug-only target. Each scenario gets a fresh profile. Use local fixtures (`loadHTMLString`, file URLs) and inject a small `FilterListSource`. | M | no |
| AR-20 | P2 | Main-thread I/O | Synchronous disk reads and writes run on the main thread: a favicon read inside view `body`, megabyte-sized filter lists, Dark Reader's source, every `JSONFileStore` save. The favicon cache never evicts. | FaviconStore.swift:12,26,55-56; AdBlockFeature.swift:36-44,150,156,277-283; DarkPagesFeature.swift:13-14 | A background actor for file I/O and `NSCache` for icons. | S | no |
| AR-21 | P2 | Agents | Waiting for a page to load is done by polling with 200 ms sleeps (plus a fixed 300 ms and 200 ms). Page tools size the viewport from `selectedPage`, which creates, and so wakes, the user's hibernated tab. | BrowserModel+Agents.swift:103; BrowserModel+PageTools.swift:12,32,45-49; PageController.swift:116; ProfileSession.swift:45 | `PageController.waitForNavigation(timeout:)` driven by didFinish and didFail. The window publishes its card size. | S | yes |
| AR-22 | P2 | Errors | `perform` beeps for every error, so messages like "Open a second tab first." never reach the user. There is no `os.Logger` anywhere. | BrowserModel+Commands.swift:35-39,97 | A short HUD message for failures the user started, and Logger categories (persistence, adblock, agents). | M | yes |
| AR-23 | P2 | MCP/CLI | A non-integer number is reported as `wrongType(expected: .string)`. `koru list` turns every `_` into `.`, which breaks any ID that contains `_`. `pair()` ignores a failed `createFile`. Line buffers copy the remaining data on every line (O(n²) for big replies). | MCP.swift:124; koru/main.swift:154,141-145,77-80; AgentServer.swift:186-190 | Fix these with the shared helpers in §3. | S | no |
| AR-24 | P2 | Concurrency | The timeout Task in `Once` is never cancelled, so one sleeping Task is left per agent call. `Updater` uses `MainActor.assumeIsolated` in a nonisolated delegate, which traps if Sparkle ever calls it off the main thread. A connection's requests run strictly one at a time and `notifications/cancelled` is ignored, so a 15 s page tool stalls the agent. | PageController.swift:333-345; Updater.swift:27-29; AgentServer.swift:85-105; MCP.swift:93-94 | Keep and cancel the timeout task. Use `DispatchQueue.main.sync` or a `Task` hop. Handle requests concurrently, with cancellation by request id. | S | no |
| AR-25 | P2 | Naming | Feature IDs mix `dark-pages` and `adblock`. Content worlds mix `koru.dark-pages` and `koru-agent`, next to the prefix `koru.adblock.`. `perform(CommandSuggestion)`, `perform(CommandInvocation)` and `run` overlap. `agents.stop` actually pauses. `SettingsPane.tint` is a String that the UI maps to a Color with a switch. | DarkPagesFeature.swift:8,28; AdBlockFeature.swift:11,19; PageController.swift:65; BrowserModel.swift:324; BrowserModel+Commands.swift:35; SettingsPane.swift:29-39; SettingsView.swift:221-231 | A naming table in ARCHITECTURE.md: kebab-case feature IDs, worlds named `koru.<feature>`. Rename the suggestion overload to `accept(_:)`. | S | partly |
| AR-26 | P2 | Docs drift | ARCHITECTURE.md describes `History.sqlite`, history in the command bar, `EventBus`, `static var id`, `FeatureContext` and storage per profile. None of these exist. | ARCHITECTURE.md "Packages", "Core" 4, "How a feature plugs in", "Data" | Mark them as planned, or link each to its AR item. | S | no |

## 3. Duplication

| # | What | Copies | Fold into |
|---|---|---|---|
| D1 | Host normalization ("drop www.") | Favorites.swift:21-24; FaviconStore.swift:64-67; AddressPill.swift:33-37; CommandBarSearch.swift:89 (bug: `replacingOccurrences` also removes "www." in the middle of a host); ContentBlocking.swift:635-640 | `URL.siteKey` / `Host.normalized` in core, with tests |
| D2 | Newline framing over a byte buffer | AgentServer.swift:184-192; koru/main.swift:74-86; SmokeTest.swift:428-435 | `LineFramer` struct in core (index-based, no copy per line), tested on Linux |
| D3 | CommandValue ↔ JSONValue | MCP.swift:116-127; koru/main.swift:169-176 | `CommandValue(json:)` / `JSONValue(_ value:)` in MCP.swift |
| D4 | Configuring a JSONEncoder (pretty, sorted keys, no escaped slashes, ISO dates) | JSONFileStore.swift:35-40; Commands.swift:159-164; Profile.swift:155-159; Agents.swift:191-192; AdBlockFeature.swift:277-283; MCP.swift:171-175; ContentBlocking.swift:554-559; PageActions.swift:92-94 | `JSONCoding.stable` / `.compact` factories. AdBlock uses `JSONFileStore` |
| D5 | Unique name with a number suffix | Profile.swift:73-79, 82-87, 162-168 | `ProfileList.uniqueName(base:startingAt:)` |
| D6 | Wiring a new session (selectsOpenedPage + install) | BrowserModel.swift:135-146 vs 221-228 | `makeSession(id:tabs:library:)` |
| D7 | User command vs agent twin | BrowserModel+Commands.swift:44-75,144-148 vs BrowserModel+Agents.swift:14-56 | `CommandContext` (AR-02) |
| D8 | Waiting for a page to load | BrowserModel+Agents.swift:103; BrowserModel+PageTools.swift:45-49 | `PageController.waitForNavigation` (AR-21) |
| D9 | Toggling a favorite | BrowserModel.swift:247-254; SidebarView.swift:24-30 | `favorites.toggle id=` (AR-03) |
| D10 | Writing to the pasteboard / Copy Link | BrowserModel+Commands.swift:64-67; TabRow.swift:56-60; AgentConnect.swift:27-28 | `Pasteboard.copy(_:)`; TabRow runs `tabs.copyLink id=` |
| D11 | Alert or panel as a sheet, else `runModal` | PageController.swift:299-318; AgentConnect.swift:48,81-86; BrowserWindowController.swift:106,123-126 | `present(_ alert:, for window:)` that never goes app-modal for background pages (AR-14) |
| D12 | Re-arming `withObservationTracking` | BrowserApplication.swift:77-90, 93-104; BrowserLayoutView.swift:74-83 | `observe(_ read:, onChange:)` helper that re-arms itself (Observations API once the macOS target allows it) |
| D13 | Splitting rules into lists of 40,000 | ContentBlocking.swift:526-540; AdBlockFeature.swift:192-197 | one core function (AR-16) |
| D14 | Command titles and shortcuts | descriptor titles in BuiltInCommands.swift vs the same strings in MainMenu.swift:24-102, plus 25 `@objc` forwarders in BrowserWindowController.swift:56-81 | `shortcut` field on the spec; build the menu from the catalog |
| D15 | Choice lists | `commandEntries` (BrowserModel+Commands.swift:182-217) vs the Settings pickers (SettingsView.swift:99-165), with different wording ("15 Minutes" / "After 15 minutes") | the spec's `choices` is used by both |
| D16 | Tab id argument with a default | Commands:56,145,148; Agents:27,40,43 | `ctx.tab(invocation)` |

## 4. Refactor plan for the L items

**AR-01 + AR-02 + AR-12: command specs (do this first: it removes most hot-file conflicts).**
The docs side moves with it: each area's rows go to `docs/commands/<area>.md` and its feature
section to `docs/features/<feature>.md` (backlog: "One structure for docs").
1. Add the following to core, without touching the existing dispatch: `CommandSpec` (descriptor, `run: (CommandContext) async throws -> CommandResult`,
   `choices`, `agentAccess`, `shortcut`), the `BrowserState` protocol (what a command may read and change) and `CommandContext`.
   Add a Linux test with a fake state. No hot files are involved.
2. In `run(_:)`, look up the spec first and fall back to the old switch otherwise. One small edit to BrowserModel+Commands.swift.
3. Move commands one domain per PR (tabs, page, split, profiles, settings, agents, app): each PR adds a `*Commands.swift`
   file and deletes its cases from `runBuiltIn`, `runForAgent` and `commandEntries`. Agent behavior comes from `ctx.source` and
   `ctx.defaultTab()`, not a second switch.
4. Features return `[CommandSpec]` (AR-10). Their IDs leave BuiltInCommands.swift. `MCPServer` reads the live catalog.
5. Build MainMenu from the specs' `shortcut`. Delete the `@objc` forwarders and add the missing commands (AR-03).
6. Assert at launch and in the smoke test that every descriptor has a spec, then delete `runBuiltIn`.
Risk: medium. Behavior stays the same if each step keeps the current smoke checks green. Biggest risk: the agent rules (focus,
background tabs) drifting during the move, so add a core test per domain before moving it. Merge step 2 when no command PR is open.

**AR-09: break up BrowserModel (after the command specs, which remove about 450 lines from it).**
1. Make `ProfileSession.tabs` `private(set)`, with mutation methods that save from `didSet`. Delete the facade methods; callers use
   `model.session(for:)`, or `ctx` for commands.
2. Pull out `ProfileStore` (profiles, sessions, the four stores, migration, import/export) and route its saves through the
   AR-06 coordinator.
3. Pull out `AgentController` (activity, access, agent profile, the popup policy). `AgentServer` depends on it, not on the whole model.
4. What stays in `BrowserModel` is a thin root holding these parts plus features and settings.
Risk: medium-low and mechanical. It touches every BrowserUI view, so do it in one short-lived PR while nothing else is open.

**AR-08: more than one window.**
1. Introduce `WindowState` (@Observable: `profileID`, `commandBar`, `whatsNew`, card size). `BrowserWindowController` owns
   it. Views read the profile and the command bar from it. `currentURL`/`reloadCurrentPage` go to the key window.
2. `ProfileSession.tabs.selectedID` becomes the per-window selection, or each window gets its own `TabList` per profile.
   Decide this first: Safari-style windows (their own tabs) or Arc-style (shared tabs, different spaces).
3. `BrowserApplication` keeps `[BrowserWindowController]`, ⌘N runs a new `windows.new` command, and session restore saves
   the window list.
Risk: high. It changes what Session.json means, so it needs the schema version from AR-06 first. Do it after AR-01 and AR-09.

**Order:** S items that touch no hot files now (see summary) → AR-06 coordinator + schema version → AR-01 steps 1-2 →
AR-03 commands → AR-01 steps 3-6 domain by domain → AR-05 observation split → AR-09 → AR-10/11 FeatureKit + AdBlockRules →
AR-08 windows → AR-04 localization catalog, before the first non-English build.

## Status on 2026-12-17

Re-check of every finding against `main` at `39cb981` (about 63,000 lines of Swift, 359 commits after the first review).
Line numbers above are stale; this table is the current state.

| Status | Findings |
|---|---|
| Fixed | AR-07 (install is synchronous), AR-15 (crash reloads are limited, downloads exist), AR-04 (one catalog in the app, by design: [LOCALIZATION.md](LOCALIZATION.md)), AR-18 (index built once, ranking in `onChange`), D7, D9; later: AR-13 (#239: zoom and favorites aren't agent tools), AR-16 + D13 (`ContentBlockerJSON.chunks`; blocking lists are encoded once a conversion, so a site change re-encodes only the tail), D2 (the smoke test reads lines with `LineFramer`), D4 (`JSONCoding.compact`/`.pretty`), D5 (`ProfileList.uniqueName`), AR-14 (pairing asks in a sheet and names the agents' profile; a refusal quiets pairing for a minute), AR-24 (the timeout task is cancelled with the answer, agent requests run side by side and can be cancelled, `Updater` no longer uses `assumeIsolated`), AR-11 (the rules, the list sources and the blocked-request estimate are in the Foundation-only `AdBlockRules` target, tested on Linux, and its `adblock.*` commands are the feature's; `AdBlockSites` stays in the core, where site rules, dark pages, cookie banners and user agents use it), AR-20 (favicon, filter-list and Dark Reader files are read off the main thread; memory keeps the icons of the 500 sites used last) |
| Fixed by this review's PRs | D1 (`HostName.withoutWWW`, also fixes ⌘T dropping "www." in the middle of a host), D3, AR-23 (wrong-type errors name the real type, `koru pair` checks the token write, `koru` frames lines with `LineFramer`), AR-26 (ARCHITECTURE.md marks `FeatureContext` as planned) |
| Partly fixed | AR-03 (`page.stop`, `agents.revoke`, `profiles.rename` and `profiles.delete` exist, and Settings runs them; the profile symbol is still written directly), AR-05 (progress no longer writes tabs; favicons are observed per site; each awake tab has its own observed `PageModel` with progress kept apart, so a tick redraws only the loading bar and a page's change only its row; the window layout is tracked apart from the pages; a title change alone redraws only its row: `tabs` takes it when a load ends, the address changes or the page sleeps, and the save, agents, ⌘T and features read `tabsWithLiveTitles`), AR-06 (every store the model changes is written off the main thread and flushed on quit; files carry `schemaVersion` with migrations; an unreadable `Profiles.json` is rebuilt from the profile folders; a bad tab is dropped alone; downloads, What's New, import-offer, page-watch and crash-report files too; failed writes and set-aside files are logged through `SaveProblems` in the "Persistence" category, and the features' own files (ad block, dark pages, hidden elements, extensions, feature site lists, the meaning index) go through the same writer), AR-10 (a feature declares its own commands with `BrowserFeature.commands`, and the agent servers read the live catalog, so a removed feature takes its MCP tools with it; every feature's descriptors left `BuiltInCommands.swift` for a `<Feature>Commands` list of their own (Foundation-only, so the core tests still check them); features install through `FeaturePageContent`, which only adds, never the raw `WKUserContentController`; a feature adds a section to any Settings pane (`settingsPane` + `settingsView()`) and gets a folder in each profile (`storageDirectory(featureID:profileID:)`, deleted with the profile; a private window's is temporary); still: `static var id`, events (features follow tabs with `pagesDidChange(in:)`), and the panes themselves stay Koru's, Extensions included), AR-12, AR-17, AR-22 (toasts; no `Logger` categories), AR-25, D16, AR-09 (steps 1-2 and D6: `ProfileStore` owns the profiles, their folders and the open sessions, and every new session is connected in one place; `ProfileSession.tabs` is `private(set)` and saved after every change, changed through `editTabs`; `ProfileHistory` owns History.json; the split and favorite facades are gone; `AgentController` owns Agents.json, ChatGPT's remote access, agents' downloads, agent activity and the popup policy, and `AgentServer` and `RemoteAgentServer` depend on it alone; `BrowserModel`'s type body is under the 450 target; the read facades `agent`, `favorites`, `favoriteSites`, `listedTabs`, `archivedTabs`, `sitePermissions`, `canReopenClosedTab` and `installedScriptCount` are gone: callers read `agents.activity` and the session), AR-08 (each window has a `WindowState` and its views read their own window's session; `window.new` (⌘N) opens a window per profile, commands act on the window in front, Windows.json brings them back; Session.json is unchanged because a profile shows in one window at a time; `tabs.moveToWindow` and dragging a tab onto another window move it there; still: two windows on one profile, which needs a selection per window) |
| Open, small | AR-21, D6, D10, D11, D12, D15 |
| Open, large | AR-01 + AR-02 (`runBuiltIn` is gone: every command runs from a `CommandRunner` in its group's file and the smoke test checks each has one; still open: descriptors stay in core, menu titles in `MainMenu`; AR-02 is done: every command runs once for the user and agents through `CommandContext`, window handlers too (`handle(_:inContext:)`), and `runForAgent` is gone), AR-19, D14 |

**Next, in order:** AR-13 + the rest of AR-14 → AR-01 steps 1-2 (spec lookup in `run(_:)` plus a check that
every descriptor has a runner) → AR-05 title out of `TabList` observation. AR-01 is still the change that most reduces how many
files a new command touches; start it when no open PR edits `BrowserModel+Commands.swift`.
