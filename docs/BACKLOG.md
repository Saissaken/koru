# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

The Done list is frozen: don't add to it. What shipped is in `changes/` and then
`RELEASE_NOTES.md`.

## Architecture and performance

From [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md) (plans in its section 4) and
[PERFORMANCE.md](PERFORMANCE.md). Big refactors wait until few PRs are open.

- **Performance audit** ([audits/PERFORMANCE_AUDIT.md](audits/PERFORMANCE_AUDIT.md), 25 findings ranked
  by impact). All done but half of P20: the behind-window material under the opaque page (the
  glass is grouped already). Needs a Mac to check how the gaps around the page card look.

- **Opening a page in a new tab got 2× slower** (`app.commandBar.openURL.toLoaded` 311 → 767 ms
  on CI). Started: a new tab's page now starts loading at once instead of when the window next
  lays it out, and `app.tab.new.toLoaded.featuresOff` / `.without.<feature>` / `.sidebarHidden`
  show what features and the sidebar add. Cookie banners were nearly all of it; each frame now gets
  only its own rules, filtered in Swift. CI numbers checked (daily macOS runs, 2026-12-19 to 21):
  medians 1114, 1143 and 1301 ms against the 620 ms baseline, so it isn't lowered. Profiled
  (`new tab parts` in the log): Koru's own work is about 10 ms a tab; the rest is before navigation
  (300-1000 ms, WebKit starting the tab's web content process while the main thread waits up to
  0.9 s outside Koru's code, features off or not), and that wait is the swing. Left: the baseline,
  from Release runs.
- **Web content memory and hibernation.** Measured: with 20 tabs WebKit's processes hold 1614 MB
  resident, 95 MB once 19 sleep (20 processes to 4; the app process only 152 to 144 MB). Left: their
  baselines from more CI runs. Hibernation profiled (`hibernation parts` in the benchmark log): a
  redraw and a web view release between each tab's storage read was most of it; now reads first,
  one change after, 134-338 ms on CI (was 527-807). Left: lower `app.tab.hibernate.20tabs` once
  more runs agree.
- **Faster typing in ⌘T.** Done: tab, history and command text is folded once per open
  (`CommandBarIndex`), about 1.8 ms a keystroke with 500 tabs on Linux CI (was 9 ms; budget 4 ms).
  Left: stop scoring early once the top results can't change, if 5,000 history entries need it.
- **Command specs (AR-01, AR-02, AR-03).** One spec per command with its own `run`; agent rules
  from the context, not a second switch. Done: AR-01, the missing commands, AR-02 (every command
  runs once for the user and agents through `CommandContext`, window commands too; `runForAgent` is gone) and AR-03
  (`profiles.setSymbol`: Settings changes the profile icon through it).
- **Saving (AR-06).** Done (2026-12): every profile and app file the model changes (session,
  history, settings, profiles, library, permissions and the rest) is written by
  `BackgroundFileWriter`, flushed on quit; files carry `schemaVersion` with migrations in core;
  an unreadable `Profiles.json` is set aside and the list rebuilt from the profile folders; a bad
  tab loses only that tab; downloads, What's New, the import offer, page watches, crash reports and
  the features' own files too, and every failed write or set-aside file is logged (`SaveProblems`, "Persistence" category).
- **Finer observation (AR-05).** Done: progress redraws only the loading bar, a page's change only
  its own row, a title change only its row (the tab list takes it when a load ends or the page sleeps,
  the save from the live page), and the window layout is tracked apart.
- **Split BrowserModel (AR-09)** (mostly done: `ProfileStore`, `ProfileHistory` and `AgentController` are out, the
  session owns and saves its tab changes, agent activity and the popup policy are in `AgentController`, and the agent
  servers depend on it alone; the read facades `agent`, `favorites`, `listedTabs` and the like are gone: callers read
  `agents.activity` and the session), then **FeatureKit extension points
  (AR-10)** (partly done: the ad-block rules are out of the core in `AdBlockRules` (AR-11, done), features declare their
  own commands (every feature's left `BuiltInCommands.swift`) and MCP reads the live catalog, features install through
  `FeaturePageContent`, add a section to any Settings pane and get a folder per profile; left: events), then **more than one window (AR-08)** (done: ⌘N opens a window per profile, then a second one on the profile in front with its own selection, restored at launch, tabs move between windows).
- **UX audit ([audits/UX_AUDIT.md](audits/UX_AUDIT.md)).** 40 findings ranked P0–P2. UX-01, UX-10,
  UX-17 and UX-18 are done; every finding has a fix (strings go on under "Every language").
- **Every language (AR-04, UX-08).** In progress: every macOS UI language done (34, Greek and
  Malay last), German, right-to-left and double-length screenshots daily; left: fixes from
  them, and the website and docs. Plan in [LOCALIZATION.md](LOCALIZATION.md#plan).
- **Benchmarks:** Release build for the app run (started: the run names its build and works in a
  Release build with the DEBUG condition; left: the ci.yml change and baselines from it). Done:
  scrolling smoothness (`app.scroll.*`, baseline after more runs), signposts in the new tab and
  hibernation flows (`FlowTrace`), web content memory and launch restoring 50 tabs.
- **Public benchmarks against every browser** (in progress): Speedometer 3.1, JetStream 3,
  MotionMark 1.3, memory with 40 tabs and energy impact, weekly in CI ([BENCHMARKS.md](BENCHMARKS.md)).
  Tiers 1 and 2 (22 browsers) weekly, tier 3 (18 more) monthly, with launch time. Next:
  battery by hand on a real Mac laptop.
- **Scorecard** ([SCORECARD.md](SCORECARD.md)): 41 measured objectives in 9 areas, run every
  Monday. Started: website on four screens, OpenSSF Scorecard, delivery and community numbers.
  Next: Search Console clicks, `robots.txt` at the site's root, a weekly session that works the
  Chase next list once the first version's features are in.

## Now

Every point from the latest round of feedback, one line each. Area groups the work that ships
together.

| # | What | Area | Status |
|---|------|------|--------|
| 21 | Clicking the lock shows the connection, the certificate and the site's permissions and settings | Site info | Done |
| 22 | Clicking the lock must not select the whole page | Site info | Done |
| 24 | Everything looks like current macOS: System Settings layout, Liquid Glass materials, SF Symbols in colored tiles, checked against Apple's own screenshots | Design | Started |
| 29 | Security page in the docs: WebKit's per-site processes and sandbox, Koru's entitlements, what's next | Production readiness | Done |
| 31 | Confetti the first time Koru opens after an update; What's New redesigned (lines by kind, full width, build and date) and a Release Notes view with every build | Updates | Done |
| 41 | ⌥-click a tab opens it in split view next to the current one | Split view | Done |
| 42 | Full-screen video can fill only the page, keeping the window and sidebar (a setting) | Media | Done |
| 45 | Go back to the previous version when an update goes wrong, data kept (`updates.rollback`) | Updates | Done |
| 46 | Fill forms from your own Contacts card: name, email, phone, address; nothing stored, no cards (`autofill.fromContacts`) | Forms | Done |
| 51 | Import from Orion. After 50 | Import | Done |
| 52 | Links from other apps open in the profile you pick for that app: Slack in Work, WhatsApp in Personal, like Arc's Air Traffic Control (`sites.setProfileForApp`) | Profiles | Done |
| 53 | Video speed from the keyboard and ⌘T: faster, slower, back to 1×, shown for a second (`media.speedUp`, `media.slowDown`, `media.resetSpeed`) | Media | Done |
| 54 | Click links without the mouse: a shortcut puts letters on every link and button, type them to click, like Vimium (`page.linkHints`) | Navigation | Done |
| 55 | Lock a profile or private windows with Touch ID; after a while away the page stays covered until you unlock (`profiles.lock`) | Privacy | Done |
| 56 | Sidebar tinted with the page's own color (`theme-color`), as a setting; off keeps the profile color (`settings.sidebarPageColor`) | Sidebar | Done |
| 57 | Task manager: every tab with its memory and CPU; close or sleep the heavy ones from there or ⌘T (`tabs.taskManager`). After 43 | Hibernation | Done |
| 58 | See Markdown, JSON, CSV and code formatted in a tab: rendered Markdown, a JSON tree, a table, colored code, with a Raw switch (`viewer.toggleRaw`) | Viewer | Started |

## Next

- **Security audit, what is still open** ([audits/SECURITY_AUDIT.md](audits/SECURITY_AUDIT.md)):
  the owner deletes the old repository Sparkle secret and gets a Developer ID so the cask keeps quarantine.

- **Quiet polish: media keys.** Left: check on a Mac that WebKit's Now Playing follows the last
  tab with two tabs playing.
- **Web compatibility fixes, from [audits/COMPAT_AUDIT.md](audits/COMPAT_AUDIT.md):**
  check client certificates on a real site. Passkeys wait for the Developer ID.

25. **Watch a page.** "Tell me when the price drops": Koru checks a page in the background and
    sends a notification when a plain-language condition is met; rules for prices, stock and text,
    Apple's on-device model for the rest (`watch.add`, `watch.list`, `watch.remove`, `watch.check`).
    Watched pages are in Settings › Websites; pages due while Koru was closed are checked on launch.
    Next: keep checking while Koru is closed, with a login-item helper (needs a Developer ID).

- **Brand, the rest:** a dark-appearance tweak to the icon once it's checked on a real Mac. (Website
  icon and touch icon, the cask's desc and the tour in the brand colours shipped.)

## Later

- Extensions, next: native messaging for password managers (1Password, Bitwarden). Blocked:
  WebKit routes it to Koru, not to their helpers, and the sandbox can't start them
  (docs/features/extensions.md).
- Apple Passwords and passkeys. Needs an Apple Developer account and Apple's browser
  entitlement; blocked until then. Address and card autofill wait for this too: no password or card store
  of Koru's own.
- DNS-over-HTTPS of its own for each profile. Blocked: WebKit has no resolver per data store
  (the proxy per profile shipped; see docs/features/profile-proxy.md).

## Done

- Screenshots to the clipboard: ⇧⌘2 picks an area or an element, or takes the full page
  (`screenshot.capture`, `screenshot.copyPage`).
- On-device AI with Apple Intelligence: Summarize, Translate and Ask About This Page in a glowing
  Liquid Glass card, streaming, long pages by parts, follow-ups, for agents too (`ai.summarize`,
  `ai.translate`, `ai.ask`, `ai.stop`, `ai.copy`, `ai.close`, `ai.status`).
- Undo instead of "Are you sure?": clearing downloads happens at once with a 5-second Undo toast
  and ⌘Z (`toast.undo`). Closing several tabs, Clean Up and deleting folders use the same toast
  when they land.
- Develop menu: Show JavaScript Console (`dev.showConsole`), Empty Caches (`dev.emptyCaches`), user
  agent for this site; `page.console` for agents.

- HTTPS first with HTTP fallback (`settings.httpsUpgrade`).

- Make Koru the default browser (`app.makeDefaultBrowser`, Settings › General) and Inspect Element
  (`page.inspect`, ⌥⌘I, right-click).

- Find in page (⌘F, ⌘G, ⌘⇧G) with the system find bar, print (⌘P) and Save as PDF:
  `page.findText`, `page.findNext`, `page.findPrevious`, `page.print`, `page.savePDF`.
- Private browsing (⌘⇧N): an in-memory session with its own data store, no history or saved
  tabs, notifications refused, invisible to agents (`private.open`, `private.close`).
- Quality-of-life touches: links from a page open below it in order, closing returns to the opener, ⌘⇧T and ⌘Z reopen a tab in place, pasted addresses unwrapped, ⌘T keeps a dismissed draft for a minute, Dock download progress and Finder's "Where from".
- Dark pages: automatic darkening of light pages only (a setting), ⇧⌘D per site, remembered (`darkPages.toggleForSite`, `darkPages.resetSite`, `darkPages.auto`, `darkPages.status`).
- Keyboard shortcuts for every command: Settings › Keyboard Shortcuts, `shortcuts.list`,
  `shortcuts.set`, `shortcuts.remove`, `shortcuts.reset`, `shortcuts.show`.
- ⇧⌘C copies the page address with a "Link Copied" confirmation (`tabs.copyLink`).
- Drag to reorder tabs, favorites and profiles, with trackpad feedback; favorites own their tab (`tabs.move`, `favorites.move`, `profiles.move`).
- Arc gestures: swipe sideways on the sidebar to switch profile, following the fingers (`profiles.next`, `profiles.previous`, ⌥⌘→ ⌥⌘←); drag a tab up into the favorites.
- Site permissions: native prompts, remembered per site and profile, Settings › Websites,
  `permissions.list`, `permissions.set`, `permissions.reset`; web notifications while the tab is open.
- Liquid Glass: built with the macOS 26 SDK, glass command bar, Settings back and forward.
- Design guide ([DESIGN.md](DESIGN.md)) and how Arc, Dia, Zen and Safari do it ([research/BROWSERS.md](research/BROWSERS.md)).
- Window without a title bar: window buttons in the sidebar's top row on either side, New Tab
  above the tab list, ⌘Q asks first (`settings.confirmQuit`), swipe setting (`settings.swipeNavigation`), hidden sidebar shows when the pointer reaches the edge.
- History per profile, in ⌘T, `history.search`, `history.clear`.
- Every action is a command, in ⌘T ([COMMANDS.md](COMMANDS.md)).
- MCP server, `koru` command line, Connect Claude / Claude Code / Codex, background agent
  tabs with Follow and Stop, `page.read`.
- Ad blocker: EasyList and EasyPrivacy as WebKit content rules, `adblock.toggleForSite`,
  `adblock.status`.
- Release notes: `RELEASE_NOTES.md`, "What's New" in the app, GitHub release bodies.
- Settings like System Settings: searchable sidebar of panes, scrolling form, `settings.open pane=…`.
- Split view: two tabs side by side (`split.open`, `split.close`, `split.swap`, `split.focusOther`).
- Command bar puts the cursor in the search field when it opens.
- Page tools for agents: `page.find`, `page.click`, `page.type`, `page.scroll`,
  `page.screenshot`, `page.wait`, `page.press`.
- Agent profile: agents work in a profile of their own, apart from yours (`agents.profile`).
- Downloads to the Downloads folder with a small panel (`downloads.show`, `downloads.list`,
  `downloads.start`, `downloads.open`, `downloads.reveal`, `downloads.cancel`, `downloads.clear`).
- Site information: the lock shows connection, certificate and cookies; Not Secure and
  Not Private warnings (`site.info`, `site.certificate`, `site.clearData`).
- Security review of the app in [SECURITY.md](SECURITY.md).
- Sites that always open in a profile (`sites.setProfile`, `sites.clearProfile`, `sites.list`).
- Website on GitHub Pages (`site/`, built with the release notes by `scripts/build-site.sh`).
- Reader mode with Readability (`reader.toggle`, ⇧⌘R).
- Ad blocker: about how many requests were blocked on the page, by the address (`adblock.status` `blockedOnPage`).
- Downloads: resume (`downloads.resume`), a download folder (`settings.downloadFolder`) and
  "Ask where to save each file" (`settings.askWhereToSave`).
- ChatGPT: MCP over HTTP through a Cloudflare quick tunnel, with a secret address that turns off
  by itself (`agents.connect client=chatgpt`, `agents.remoteStop`, `agents.remoteStatus`).
- Agent profile sign-ins: chosen sites' cookies copied from your profile into the agent profile
  (`agents.shareSignIn`, `agents.unshareSignIn`, `agents.sharedSignIns`, `agents.syncSignIns`).
- Page tools in iframes (cross-origin too) and open shadow DOM, with real mouse and text input
  where WebKit takes it (`trusted`).
- Cookie banners rejected with DuckDuckGo Autoconsent (`cookieBanners.toggleForSite`, `cookieBanners.status`).
- Website and docs at saissaken.github.io/koru (`website/`, Astro and Starlight): landing page,
  download and Homebrew, docs generated from FEATURES.md, COMMANDS.md and the command registry,
  release notes, benchmarks, FAQ and the Journal (RSS, social images, JSON-LD, llms.txt).
- Found and recommended: an SEO check on every page in CI, structured data and social images on
  every page, IndexNow after each deploy, and a weekly AI visibility benchmark ([GROWTH.md](GROWTH.md)).
- Agents read pages cheaply and safely: `page.snapshot` outline with refs, `page.read` in slices
  (`maxChars`, `offset`), hidden text left out, page content marked untrusted, MCP tool hints.
- Journal on autopilot: a post a day from a 30-day calendar refreshed with that day's news, in
  one voice for one audience (`website/editorial/`), checked by `website/scripts/journal-check.mjs`.

## Not planned

- A mini window for links opened from other apps.
- Spaces: profiles and folders cover it.
- Floating link previews (Peek). ⌘-click opens a new tab.
- Mini media player in the sidebar; a speaker icon on the tab is enough.
- Automatic Picture in Picture when you leave a tab.
- Custom styles per site (Boosts).
- Web panels and sites as Dock apps; favorites cover them.
- Sync. Profiles move between Macs with export and import.
