# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

The Done list is frozen: don't add to it. What shipped is in `changes/` and then
`RELEASE_NOTES.md`.

## Architecture and performance

From [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md) (plans in its section 4) and
[PERFORMANCE.md](PERFORMANCE.md). Big refactors wait until few PRs are open.

- **Performance audit** ([audits/PERFORMANCE_AUDIT.md](audits/PERFORMANCE_AUDIT.md), 22 findings ranked
  by impact). Round 1 (in progress): page-load ticks no longer rewrite tabs and history, memory
  pressure and a 30-awake-tab cap, quieter timers. Next: session save off main (P3), sidebar with
  500 tabs (P6), agents' tabs throttled again (P7), Dark Reader only in dark mode (P9).

- **Opening a page in a new tab got 2× slower** (`app.commandBar.openURL.toLoaded` 311 → 767 ms
  on CI). Started: a new tab's page now starts loading at once instead of when the window next
  lays it out, and `app.tab.new.toLoaded.featuresOff` / `.without.<feature>` / `.sidebarHidden`
  show what features and the sidebar add. Cookie banners were nearly all of it; each frame now gets
  only its own rules, filtered in Swift. Next: check the CI numbers, lower the baseline toward 350 ms.
- **Measure web content memory** (WebKit's processes) so hibernation's real saving shows; the app
  process alone goes from 152 to 144 MB when 19 of 20 tabs sleep. Then make hibernation off-main
  (about 300 ms for 20 tabs today).
- **Faster typing in ⌘T.** Done: tab, history and command text is folded once per open
  (`CommandBarIndex`), about 1.8 ms a keystroke with 500 tabs on Linux CI (was 9 ms; budget 4 ms).
  Left: stop scoring early once the top results can't change, if 5,000 history entries need it.
- **One structure for docs (with AR-01).** Move the remaining sections of `FEATURES.md` and the
  areas of the "All commands" table in `COMMANDS.md` to `docs/features/` and `docs/commands/`,
  one area per change, when few PRs are open. The command specs below do the same for the code.
- **Command specs (AR-01, AR-02, AR-03).** One spec per command with its own `run`; agent rules
  from the context, not a second switch. Then the missing commands (`page.stop`, profile rename
  and delete, revoke one agent). Start when no command PR is open.
- **Saving (AR-06).** Done (2026-12): the session, history and tab histories are encoded on the
  main thread and written by `BackgroundFileWriter` (one write a file, last one wins, flushed on
  quit); tab histories are one file a tab, written only when they change and read lazily. Left:
  move settings, profiles, library and permissions to the same writer, a schema version; never
  replace an unreadable `Profiles.json`; keep the readable tabs when one is bad.
- **Finer observation (AR-05).** Page-load progress must not rebuild the window layout or every
  sidebar row.
- **Split BrowserModel (AR-09)**, then **FeatureKit extension points and ad-block rules out of
  core (AR-10, AR-11)**, then **more than one window (AR-08)**.
- **UX audit ([audits/UX_AUDIT.md](audits/UX_AUDIT.md)).** 40 findings ranked P0–P2. Next:
  Import and default browser inside the welcome tour once #55 and #36 land (UX-01), error page actions (UX-10), recently closed kept across
  launches (UX-11), Help menu and fuller menus (UX-17), fuzzy ⌘T ranking (UX-18).
- **Every language (AR-04, UX-08)** ([LOCALIZATION.md](LOCALIZATION.md)). Koru follows the
  language picked in macOS, English when there's no translation; it must read as if written in
  that language and look as polished as in English. In order:
  1. *In progress:* one String Catalog in the app that every nightly fills with new strings by
     itself, and the first 11 languages (Spanish for Spain and Latin America, Portuguese
     (Brazil), French, German, Italian, Japanese, Simplified Chinese, Korean, Russian, Dutch).
  2. Pseudo-localization (longer, accented text) and a right-to-left run of the UI screenshots in
     CI, to find untranslated text and layouts that cut or overlap. Core messages shown in the UI
     (download states, import summary, command errors) move to the catalog.
  3. More languages in batches, with Apple's terms for system things: Traditional Chinese,
     Polish, Turkish, Ukrainian, Swedish, Danish, Norwegian, Finnish, Czech, Arabic, Hebrew, Hindi, Thai, Vietnamese, Indonesian and the rest macOS offers.
  4. The website and docs in the same languages.
- **Small fixes that touch no busy files:** AR-07, AR-14, AR-15, AR-16, AR-20, AR-23, AR-24,
  AR-26, duplications D1-D5 and D13.
- **Security:** commit `Package.resolved` to pin Sparkle; fuzz tests for the filter list and MCP
  parsers ([SECURITY_CHECKS.md](SECURITY_CHECKS.md)).
- **Privacy, from [audits/PRIVACY_AUDIT.md](audits/PRIVACY_AUDIT.md):** a smoke check that
  tracking prevention is on (PA-10); say in Settings › Agents that Cloudflare sees remote-agent
  traffic (PA-06). New features it suggests wait for a yes, in the audit's Proposals section.
- **Split SmokeTest.swift by area** (one file per feature's checks), then lower the lint limits
  for file and type length back to 700 and 450.
- **Benchmarks:** Release build for the app run, launch restoring 50 tabs, web content memory,
  scrolling smoothness, signposts in the real flows.
- **Public benchmarks against every browser** (in progress): Speedometer 3.1, JetStream 3,
  MotionMark 1.3, memory with 40 tabs and energy impact, weekly in CI ([BENCHMARKS.md](BENCHMARKS.md)).
  Tier 1 (13 browsers) runs now. Next: launch time, tier 2 Mac browsers, tier 3 AI browsers,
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
| 0 | **Import from Arc before it shuts down (2026-12-22)**: spaces, pinned tabs with folders, open tabs, favorites, history, bookmarks and sign-ins; Chrome and Safari too. First-run card, ⌘T and `import.*` commands | Import | In review |
| 1 | ⌘T puts the cursor in the search field | Command bar | Done |
| 2 | ⌘T finds any page from history without retyping it | Command bar | Done |
| 3 | Updates download and install by themselves; never a dialog, never a restart on their own; "Restart to Update" in the sidebar | Updates | Done |
| 4 | What's New appears in the sidebar, not over the page; the sidebar is how Koru talks to you | Updates | Done |
| 5 | No title bar: traffic lights on the same row as sidebar toggle, back, forward, reload, like Arc; the page uses all the height | Window | Done |
| 6 | No black band at the top in full screen | Window | Done |
| 7 | A visible button to show and hide the sidebar; with it hidden, the traffic lights hide too and come back on hover at the edge (as in Arc) | Window | Done |
| 8 | Dragging inside the sidebar never moves the window (only its empty top strip does) | Window | Done |
| 9 | Reorder tabs by dragging | Drag and drop | Done |
| 10 | Reorder favorites by dragging | Drag and drop | Done |
| 11 | Reorder profiles by dragging | Drag and drop | Done |
| 12 | Haptic feedback on the trackpad while dragging and when items snap into place | Drag and drop | Done |
| 13 | New-tab button above the tab list, always visible while the list scrolls | Sidebar | Done |
| 14 | Clicking a favorite goes to its tab; it never adds a duplicate tab | Sidebar | Done |
| 15 | Confirm ⌘Q when tabs are open, with a setting to turn it off | Safety | Done |
| 16 | Setting to turn off swipe back and forward | Safety | Done |
| 17 | Back and forward history of each tab survives a restart | Web compatibility | Done |
| 18 | A current user agent: Safari's current version, not the one WebKit reports (sites called Koru "Safari 18.4, outdated") | Web compatibility | Done |
| 19 | Present as another browser (latest Chrome, Firefox, Edge, Safari), generated automatically, for everything or per site; `site.userAgent` | Web compatibility | Done |
| 20 | Pages that fail show an error page with the reason and Try Again, never a blank page (seen on whatismytools.com); a web process crash reloads with a notice | Web compatibility | Done |
| 21 | Clicking the lock shows the connection, the certificate and the site's permissions and settings | Site info | In review (PR 28) |
| 22 | Clicking the lock must not select the whole page | Site info | In review (PR 28) |
| 23 | Site permissions like other browsers: camera, microphone, location, notifications, screen sharing, pop-ups, autoplay; ask, remember per site, change later | Site info | Done |
| 24 | Everything looks like current macOS: System Settings layout, Liquid Glass materials, SF Symbols in colored tiles, checked against Apple's own screenshots | Design | Started |
| 25 | Design guide in the repo (`docs/DESIGN.md`): spacing, materials, motion, haptics, so every feature looks and feels the same | Design | Done |
| 26 | How Arc, Dia, Zen and Safari handle the window, the sidebar and these features: written down before building | Design | Done |
| 27 | Modern web features audit: push notifications, downloads, print, find in page, picture in picture, file uploads, WebAuthn, clipboard, full screen video, DRM; what works, what's missing | Production readiness | Done |
| 28 | What a complete browser needs before a public 1.0, as a checklist in `docs/RELEASE_CHECKLIST.md` | Production readiness | Done |
| 29 | Security page in the docs: WebKit's per-site processes and sandbox, Koru's entitlements, what's next | Production readiness | In review (PR 28) |
| 30 | Answer in the docs which browser Koru says it is, and why | Web compatibility | Done |
| 31 | Confetti the first time Koru opens after an update; What's New redesigned (lines by kind, full width, build and date) and a Release Notes view with every build | Updates | In review |
| 32 | Natural-language commands in ⌘T with Apple's on-device model ("close all YouTube tabs"), with a preview before anything that can't be undone (approved) | Command bar | In progress |

## Next

- **Search by meaning in ⌘T** (approved 2026-12-16, in progress). ⌘T finds pages by what they're
  about, not only their words, from fingerprints made on the Mac by Apple's language models
  (`search.meaning`, `search.meaningStatus`). Tuned from the macOS eval: 14 of 25 paraphrased
  queries found, 0 of 10 unrelated show anything. Next: index open tabs that aren't in history.
  Private windows are never indexed.
- **Quiet polish: media keys, Back history, link address.** In review: hold Back or Forward
  for the tab's history (`page.goToHistory`), the link address at the bottom of the page, and
  `media.playPause` / `media.showPlaying` on the tab that played last. Left: check on a Mac that
  WebKit's Now Playing follows the last tab with two tabs playing, and a speaker icon with
  `tabs.mute` (Basics, below).
- **Arc gesture parity, the rest** (bugs, from comparing with Arc): drag a tab onto a profile
  icon to move it there (`tabs.moveToProfile`); drag a favorite down into the list to remove it;
  ⌘-click Back or Forward opens it in a new tab and ⌘-click Reload duplicates; middle-click a tab
  closes it; tabs animate when they close; hovering a favorite shows its title sooner.
- **Gaps before 1.0**, from [FEATURE_GAPS.md](FEATURE_GAPS.md): certificate error "visit anyway", crash banner polish. Checklist: [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).
- **Developer tools, the rest:** responsive design mode (page at iPhone and iPad sizes,
  `dev.responsive`), disable caches while the inspector is open, network log for agents.
- **Crash reports in Settings › Privacy.** The list and Share button for what ⌘T already does
  (`diagnostics.*`, [SECURITY.md](../SECURITY.md#crash-reports)).
- **Check the built app's entitlements in CI** against `security/entitlements.txt`
  ([SECURITY.md](../SECURITY.md#sandbox-and-hardened-runtime)).
- **Site permissions, the rest:** screen sharing, pop-ups and autoplay per site, in the same
  `permissions.set` command and Settings › Websites.
- **Web compatibility fixes, from [audits/COMPAT_AUDIT.md](audits/COMPAT_AUDIT.md):** a
  "Pop-up blocked" notice with Open; client
  certificates; open-panel `accept` filters; a weekly report-only sweep of about 30 public sites on
  the CI Mac. Passkeys wait for the Developer ID.

1. **Basics every browser has**, from the 1.0 audit (FEATURE_GAPS.md):
   - HTTPS by default: warn before falling back to HTTP (the upgrade itself is done).
   - Certificate error page with "Visit Anyway" for this site and session.
   - Mute a tab, speaker icon in the sidebar (`tabs.mute`).
   - Zoom remembered per site (`site.zoom`).
   - Share the page: Mail, Messages, AirDrop (`page.share`).
   - Spelling and Grammar items in the Edit menu.
   - VoiceOver and Full Keyboard Access audit of the sidebar and the command bar.
   - Recently closed tabs as a list in ⌘T, not only ⌘⇧T (`tabs.recentlyClosed`).
   - Rename a tab (`tabs.rename`).
   - Block autoplay with sound, with an exception per site (`site.autoplay`).
   - WebRTC IP protection, so a VPN doesn't leak your address; "Allow for This Site".
   - No "Visit Anyway" on certificate errors for sites on the HSTS preload list.
   - Help › Send Feedback: bugs to GitHub Issues, ideas to Discussions (`app.feedback`). Done.
2. **Archive.** Tabs unused for 12 hours, a day or a week (Settings) close by themselves and go
   to an Archive section at the bottom of the sidebar: one click brings a tab back, and ⌘T finds
   archived tabs too (`tabs.archive`, `tabs.restoreArchived`, `settings.archiveAfter`).
3. **Folders in the sidebar.** Collapsible folders of tabs; drag tabs in and out
   (`folders.create`, `folders.rename`, `folders.delete`, `tabs.moveToFolder`).
4. **Search shortcuts in ⌘T.** "yt cats" searches YouTube, "gh koru" GitHub. Common ones built
   in; add, edit or remove your own in Settings (`searchShortcuts.add`, `searchShortcuts.remove`).
5. **Import from Arc, Chrome and Safari.** Favorites, history and cookies, so you stay signed in;
   macOS asks before Koru reads another browser's data (`import.fromBrowser`).
6. **Screenshots.** ⇧⌘2: an area, one element, or the whole page (even what's scrolled off), to
   the clipboard (`page.capture`).
7. **Profile colors.** Each profile tints the sidebar glass with its own color (`profiles.setColor`).
8. **Clean links.** Remove tracking parameters (utm_*, fbclid, gclid…) when opening and
    copying links; off per site (`site.cleanLinks`).
9. **Quiet permission prompts.** A site asking for notifications or location without a click
    shows a small icon in the address field instead of a prompt.
10. **Ask Claude about this page.** ⌘T sends the current tab to your connected Claude through
    MCP (`agents.askAboutPage`). No API key, no AI inside Koru.
11. **Picture in Picture on demand.** A shortcut and ⌘T command pop the playing video out
    (`media.pictureInPicture`). Never automatic.
12. **Tab keys.** ⌘1–⌘8 go to that tab, ⌘9 to the last one; ⌃Tab and ⌃⇧Tab, or ⌥⌘↓ and ⌥⌘↑,
    go to the next and previous tab. All of them configurable. No separate all-tabs view: ⌘T
    already finds open tabs.
16. **Live folders.** A sidebar folder that fills itself from GitHub (your pull requests, review
    requests, issues) or an RSS/Atom feed; new items get a dot. Checks every 30 minutes
    (`folders.createLive`, `folders.refresh`).
17. **Favorites go home.** Clicking a favorite whose tab has wandered off takes it back to the
    page you saved; a command resets it too (`favorites.resetToSaved`).
18. **Split view, more.** Up to four tabs; drag a tab to the edge of the page to split; drag the
    divider to resize (`split.add`, `split.resize`).
19. **Containers.** A tab can have its own sign-ins inside a profile, so two accounts on the same
    site live side by side without a second profile (`tabs.openInContainer`, `containers.list`).
20. **Select several tabs.** ⌘-click and ⇧-click in the sidebar, then close, move to a folder or
    move to another profile together (`tabs.select`, `tabs.closeSelected`, `tabs.moveSelected`).
21. **Hide an element.** Pick a banner, popup or box on a page and it stays hidden on that site;
    undo from the lock (`page.hideElement`, `site.hiddenElements`, `site.unhideAll`).
22. **JavaScript per site.** Turn JavaScript off for one site from the lock or ⌘T
    (`site.javascript`).
23. **Handoff.** The current tab shows up on your iPhone and iPad to open there (`NSUserActivity`).
24. **Folders inside folders.** Nest folders at any depth in the sidebar, by dragging
    (`folders.moveToFolder`).
25. **Watch a page.** "Tell me when the price drops": Koru checks a page in the background and
    sends a notification when a plain-language condition is met; rules for prices, stock and text,
    Apple's on-device model for the rest (`watch.add`, `watch.list`, `watch.remove`, `watch.check`).
    In review. Next: show the watched pages in Settings, and keep checking while Koru is closed.

- **Quiet polish** (accepted one by one; [FEATURES.md](FEATURES.md) when each ships):
  - Undo instead of "Are you sure?": closing several tabs, Clean Up, clearing downloads or
    deleting a folder happens at once, with an Undo toast for 5 seconds.
  - A background tab's `alert()` or `confirm()` waits until you go back to it, with a dot on the tab.
  - Closing a tab with unsent text: Undo brings it back with the text, if WebKit allows it reliably.
  - Media keys and Now Playing control the tab that played last, not the front one.
  - Press and hold (or right-click) Back or Forward to list that tab's history.
  - Hovering a link shows its address at the bottom of the page, after a short delay, without flicker.

- **Brand, the rest:** website and Homebrew page with the icon and "A quiet browser for Mac.", onboarding
  in the brand colours, a dark-appearance tweak to the icon once it's checked on a real Mac.

## Later

- Tab drag feedback with trackpad haptics (see [DESIGN.md](DESIGN.md)).

- Chrome extensions (`WKWebExtensionController`).
- Apple Passwords and passkeys. Needs an Apple Developer account and Apple's browser
  entitlement; blocked until then. Address and card autofill wait for this too: no password or card store
  of Koru's own.
- Cookie banners: a count per page in the sidebar or the address field.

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
