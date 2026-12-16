# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

## Architecture and performance

From [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md) (plans in its section 4) and
[PERFORMANCE.md](PERFORMANCE.md). Big refactors wait until few PRs are open.

- **Hibernation must free memory.** 20 tabs: 196 MB awake, 208 MB after hibernating 19
  (`app.memory.20tabs.hibernated`). Find what keeps released pages alive; target under 80 MB.
- **Faster typing in ⌘T.** Cache normalized tab and command text; target 4 ms a keystroke with
  500 tabs (`core.commandBar.keystroke.500tabs`, now about 9 ms).
- **Command specs (AR-01, AR-02, AR-03).** One spec per command with its own `run`; agent rules
  from the context, not a second switch. Then the missing commands (`page.stop`, profile rename
  and delete, revoke one agent). Start when no command PR is open.
- **Saving (AR-06).** One debounced, off-main save coordinator with a schema version; never
  replace an unreadable `Profiles.json`; keep the readable tabs when one is bad.
- **Finer observation (AR-05).** Page-load progress must not rebuild the window layout or every
  sidebar row.
- **Split BrowserModel (AR-09)**, then **FeatureKit extension points and ad-block rules out of
  core (AR-10, AR-11)**, then **more than one window (AR-08)**.
- **Localization pipeline (AR-04).** String Catalog, `defaultLocalization`, `bundle: .module`.
- **Small fixes that touch no busy files:** AR-07, AR-14, AR-15, AR-16, AR-20, AR-23, AR-24,
  AR-26, duplications D1-D5 and D13.
- **Security:** commit `Package.resolved` to pin Sparkle; fuzz tests for the filter list and MCP
  parsers ([SECURITY_CHECKS.md](SECURITY_CHECKS.md)).
- **Split SmokeTest.swift by area** (one file per feature's checks), then lower the lint limits
  for file and type length back to 700 and 450.
- **Benchmarks:** Release build for the app run, launch restoring 50 tabs, web content memory,
  scrolling smoothness, signposts in the real flows.

## Now

Every point from the latest round of feedback, one line each. Area groups the work that ships
together.

| # | What | Area | Status |
|---|------|------|--------|
| 1 | ⌘T puts the cursor in the search field | Command bar | Done |
| 2 | ⌘T finds any page from history without retyping it | Command bar | Done |
| 3 | Updates download and install by themselves; never a dialog, never a restart on their own; "Restart to Update" in the sidebar | Updates | Done |
| 4 | What's New appears in the sidebar, not over the page; the sidebar is how Koru talks to you | Updates | Done |
| 5 | No title bar: traffic lights on the same row as sidebar toggle, back, forward, reload, like Arc; the page uses all the height | Window | Done |
| 6 | No black band at the top in full screen | Window | Done |
| 7 | A visible button to show and hide the sidebar; with it hidden, the traffic lights hide too and come back on hover at the edge (as in Arc) | Window | Done |
| 8 | Dragging inside the sidebar never moves the window (only its empty top strip does) | Window | Done |
| 9 | Reorder tabs by dragging | Drag and drop | Planned |
| 10 | Reorder favorites by dragging | Drag and drop | Planned |
| 11 | Reorder profiles by dragging | Drag and drop | Planned |
| 12 | Haptic feedback on the trackpad while dragging and when items snap into place | Drag and drop | Planned |
| 13 | New-tab button above the tab list, always visible while the list scrolls | Sidebar | Done |
| 14 | Clicking a favorite goes to its tab; it never adds a duplicate tab | Sidebar | Planned |
| 15 | Confirm ⌘Q when tabs are open, with a setting to turn it off | Safety | Done |
| 16 | Setting to turn off swipe back and forward | Safety | Done |
| 17 | Back and forward history of each tab survives a restart | Web compatibility | Done |
| 18 | A current user agent: Safari's current version, not the one WebKit reports (sites called Koru "Safari 18.4, outdated") | Web compatibility | Done |
| 19 | Present as another browser (latest Chrome, Firefox, Edge, Safari), generated automatically, for everything or per site; `site.userAgent` | Web compatibility | Done |
| 20 | Pages that fail show an error page with the reason and Try Again, never a blank page (seen on whatismytools.com); a web process crash reloads with a notice | Web compatibility | Done |
| 21 | Clicking the lock shows the connection, the certificate and the site's permissions and settings | Site info | Planned |
| 22 | Clicking the lock must not select the whole page | Site info | Planned |
| 23 | Site permissions like other browsers: camera, microphone, location, notifications, screen sharing, pop-ups, autoplay; ask, remember per site, change later | Site info | Planned |
| 24 | Everything looks like current macOS: System Settings layout, Liquid Glass materials, SF Symbols in colored tiles, checked against Apple's own screenshots | Design | Started |
| 25 | Design guide in the repo (`docs/DESIGN.md`): spacing, materials, motion, haptics, so every feature looks and feels the same | Design | Done |
| 26 | How Arc, Dia, Zen and Safari handle the window, the sidebar and these features: written down before building | Design | Planned |
| 27 | Modern web features audit: push notifications, downloads, print, find in page, picture in picture, file uploads, WebAuthn, clipboard, full screen video, DRM; what works, what's missing | Production readiness | Planned |
| 28 | What a complete browser needs before a public 1.0, as a checklist in `docs/RELEASE_CHECKLIST.md` | Production readiness | Planned |
| 29 | Security page in the docs: WebKit's per-site processes and sandbox, Koru's entitlements, what's next | Production readiness | Planned |
| 30 | Answer in the docs which browser Koru says it is, and why | Web compatibility | Done |

## Next

1. **Agent profile sign-ins.** Copy chosen sites' sign-ins from your profile into the agent
   profile, so agents can use them without seeing the rest.
2. **ChatGPT.** Needs a remote MCP endpoint; maybe through a tunnel the user turns on.
3. **Page tools in iframes and shadow DOM.** `page.find`, `page.click`, `page.type` and
   `page.scroll` reach only the main frame today.

## Later

- Liquid Glass in the main window sidebar: glass address pill, favorites and profile buttons
  (`GlassEffectContainer`), tab drag feedback with haptics.

- Chrome extensions (`WKWebExtensionController`).
- Apple Passwords and passkeys. Needs an Apple Developer account and Apple's browser
  entitlement; blocked until then.
- Cookie banner rejection, reader mode, per-site settings.
- Ad blocker: count of blocked requests per page (needs a WebKit callback, or a script that counts).
- Trusted (native) input events for page tools, for sites that check `isTrusted`.
- ⌘T **Copy Screenshot of Page** for users, built on `page.screenshot`.
- Downloads: resume a failed download, ask where to save, a setting for the folder.

## Done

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
  `page.screenshot`.
- Agent profile: agents work in a profile of their own, apart from yours (`agents.profile`).
- Downloads to the Downloads folder with a small panel (`downloads.show`, `downloads.list`,
  `downloads.start`, `downloads.open`, `downloads.reveal`, `downloads.cancel`, `downloads.clear`).
- Sites that always open in a profile (`sites.setProfile`, `sites.clearProfile`, `sites.list`).

## Not planned

- A mini window for links opened from other apps.
- Sync. Profiles move between Macs with export and import.
