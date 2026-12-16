# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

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
| 9 | Reorder tabs by dragging | Drag and drop | In review (PR 27) |
| 10 | Reorder favorites by dragging | Drag and drop | In review (PR 27) |
| 11 | Reorder profiles by dragging | Drag and drop | In review (PR 27) |
| 12 | Haptic feedback on the trackpad while dragging and when items snap into place | Drag and drop | In review (PR 27) |
| 13 | New-tab button above the tab list, always visible while the list scrolls | Sidebar | Done |
| 14 | Clicking a favorite goes to its tab; it never adds a duplicate tab | Sidebar | In review (PR 27) |
| 15 | Confirm ⌘Q when tabs are open, with a setting to turn it off | Safety | Done |
| 16 | Setting to turn off swipe back and forward | Safety | Done |
| 17 | Back and forward history of each tab survives a restart | Web compatibility | Done |
| 18 | A current user agent: Safari's current version, not the one WebKit reports (sites called Koru "Safari 18.4, outdated") | Web compatibility | Done |
| 19 | Present as another browser (latest Chrome, Firefox, Edge, Safari), generated automatically, for everything or per site; `site.userAgent` | Web compatibility | Done |
| 20 | Pages that fail show an error page with the reason and Try Again, never a blank page (seen on whatismytools.com); a web process crash reloads with a notice | Web compatibility | Done |
| 21 | Clicking the lock shows the connection, the certificate and the site's permissions and settings | Site info | In review (PR 28) |
| 22 | Clicking the lock must not select the whole page | Site info | In review (PR 28) |
| 23 | Site permissions like other browsers: camera, microphone, location, notifications, screen sharing, pop-ups, autoplay; ask, remember per site, change later | Site info | In review (PR 29) |
| 24 | Everything looks like current macOS: System Settings layout, Liquid Glass materials, SF Symbols in colored tiles, checked against Apple's own screenshots | Design | Started |
| 25 | Design guide in the repo (`docs/DESIGN.md`): spacing, materials, motion, haptics, so every feature looks and feels the same | Design | Done |
| 26 | How Arc, Dia, Zen and Safari handle the window, the sidebar and these features: written down before building | Design | Done |
| 27 | Modern web features audit: push notifications, downloads, print, find in page, picture in picture, file uploads, WebAuthn, clipboard, full screen video, DRM; what works, what's missing | Production readiness | In review (PR 29) |
| 28 | What a complete browser needs before a public 1.0, as a checklist in `docs/RELEASE_CHECKLIST.md` | Production readiness | In review (PR 29) |
| 29 | Security page in the docs: WebKit's per-site processes and sandbox, Koru's entitlements, what's next | Production readiness | In review (PR 28) |
| 30 | Answer in the docs which browser Koru says it is, and why | Web compatibility | Done |

## Next

- **Gaps before 1.0**, from [FEATURE_GAPS.md](FEATURE_GAPS.md): find in page (⌘F), print and save as
  PDF (⌘P), private window, error pages and certificate errors, HTTPS upgrade, view source and
  Inspect Element commands, Make Default Browser, crash banner. Checklist: [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).
- **Site permissions, the rest:** screen sharing, pop-ups and autoplay per site, in the same
  `permissions.set` command and Settings › Websites.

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
- Reader mode. (Cookie banner rejection: PR 23. Per-site settings: PR 28 and 29.)
- Ad blocker: count of blocked requests per page (needs a WebKit callback, or a script that counts).
- Trusted (native) input events for page tools, for sites that check `isTrusted`.
- ⌘T **Copy Screenshot of Page** for users, built on `page.screenshot`.
- Downloads: resume a failed download, ask where to save, a setting for the folder.

## Done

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
  `page.screenshot`.
- Agent profile: agents work in a profile of their own, apart from yours (`agents.profile`).
- Downloads to the Downloads folder with a small panel (`downloads.show`, `downloads.list`,
  `downloads.start`, `downloads.open`, `downloads.reveal`, `downloads.cancel`, `downloads.clear`).
- Sites that always open in a profile (`sites.setProfile`, `sites.clearProfile`, `sites.list`).

## Not planned

- A mini window for links opened from other apps.
- Sync. Profiles move between Macs with export and import.
