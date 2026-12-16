# Features

What Koru does today and how each part works. Planned work is in [BACKLOG.md](BACKLOG.md).
Every feature is also a set of [commands](COMMANDS.md).

Koru runs on macOS 15.4 or later. Stable builds run on Apple silicon and Intel Macs; nightly builds on Apple silicon only, so they ship faster.

**A new feature gets its own file** in [features/](features/) (see its README), so parallel
changes never edit the same lines. Edit a section here only to change that feature.

## Window and sidebar

- The page fills the window as a rounded card. No toolbar and no title bar strip, in a window or
  in full screen.
- The sidebar's top row sits beside the window buttons, like Arc: sidebar toggle on the left;
  back, forward and reload on the right. With the sidebar on the right, the window buttons move
  into it. Only that row drags the window; dragging elsewhere in the sidebar doesn't.
- Below it: the address, favorites, **New Tab** (always visible, above the list), the tabs and the
  profile switcher.
- ⌘S shows or hides it (`sidebar.toggle`). Settings › Appearance puts it on the left or right
  (`sidebar.switchSide`). With the sidebar hidden, the window buttons hide too; push the pointer
  to that edge and rest there a moment (150 ms; never while a mouse button is held) and the
  sidebar, with the buttons, floats over the page with a shadow. It goes away when you move well
  past it, leave the window, press Esc or click the page.
- ⌘Q asks before quitting, with "Don't ask again" (Settings › General, `settings.confirmQuit`).
  Quitting from the Dock, at logout or for an update doesn't ask.
- Two-finger swipe goes back and forward; Settings › General turns it off (`settings.swipeNavigation`).
- Drag the sidebar's inner edge to make it wider or narrower (200 to 420 points); it stops
  lightly at the default 240, and a double-click on the edge goes back to it (`sidebar.setWidth`).
  The page follows on the same frame; the width is saved when you let go.
- Drop links, text or files on the sidebar to open them in new tabs: a link opens its page, a file
  opens in Koru, text is searched. The sidebar lights up while something is over it. Up to 10 at once.
- In the ⌘Q prompt, ⌘Q again quits, like Safari; Return quits too and Escape cancels.
- Menus show only what can run now: Back and Forward follow the page, split view items need a
  split, Tab 1–8 need that many tabs. Profiles › Profile 1–9 show each profile's name, with a
  checkmark on the active one. View › Show Sidebar / Hide Sidebar says what it will do.
- History menu: Back, Forward, Reopen Closed Tab (⇧⌘T) and Clear History…, which asks first.
  Tabs menu: Copy Link (⇧⌘C).
- Help › Search Commands… opens the command bar; macOS adds its menu search field to Help.
- Window › Bring All to Front.
- About Koru shows the build number once, with the copyright and license.
- The Dock icon's menu has New Tab and each profile by name (the active one checked); picking one
  runs the same command as the menu bar.
- Two fingers sideways on the sidebar switch to the next or previous profile, like Arc's spaces.
  The favorites and tabs follow the fingers with the other profile sliding in beside them; letting
  go past about a quarter of the width, or with a flick, switches, and less springs back. The
  trackpad taps once when letting go would switch. At the first or last profile it stretches and
  springs back. Vertical scrolling never switches. ⌥⌘→ and ⌥⌘← do the same
  (`profiles.next`, `profiles.previous`). With Reduce Motion it switches without sliding.

## Welcome tour

- A clean install opens a short tour over the window, on glass with a slow wash of Koru's
  greens: the mark unfolds and "A quiet browser for Mac." appears; when Arc, Chrome or Safari is on the
  Mac, one click brings its tabs, spaces, history and sign-ins over; a small ⌘T types examples by itself;
  pick the sidebar's side (it moves behind the card at once); switch the ad blocker, cookie
  banners and dark pages; what agents can do; pick a search engine, make Koru the default browser, and Start Browsing, which
  opens ⌘T. Return goes on, Escape skips, pages slide the way you're going.
- Seen or skipped, it never shows again by itself. `onboarding.show` ("Welcome to Koru" in ⌘T)
  opens it again. People who used Koru before the tour existed don't get it after updating.

## Settings

- Laid out like System Settings: a sidebar of panes with colored icons and a search field, and a
  scrolling grouped form, so every pane fits on small screens. The window resizes and remembers
  its size.
- Panes: General (search engine, downloads), Appearance, Keyboard Shortcuts, Profiles, Performance, Features, Agents, Updates.
- ⌘, opens it; `settings.open pane=agents` (or ⌘T **Settings**) jumps to a pane.
- Back and forward in the toolbar (⌘[ and ⌘]) move through the panes you visited.

## Keyboard shortcuts

- Every shortcut runs a command, so any command can have keys: one, several or none.
- Settings › Keyboard Shortcuts lists every command with its keys and a filter (by name or by
  key, like `⌘R`). **+** records a key; hovering a key shows its remove button; the arrow resets
  one command; **Reset All Shortcuts…** goes back to the defaults.
- Commands with a choice get a line per choice: Tab 1–9, Profile 1–9, each profile by name,
  each favorite, each feature, each search engine.
- One key runs one command. A key already in use asks before moving it. Keys macOS and the Edit
  menu use (⌘Q, ⌘C, ⌘V, ⌘Z…) can't be taken, and a key needs ⌘ or ⌃ (F1–F20 work alone).
- Defaults are the usual Mac browser keys (⌘T, ⌘L, ⌘W, ⇧⌘T, ⌘R, ⌘[, ⌘], ⌃⇥, ⌥⌘↓, ⌘1–⌘9, ⌃1–⌃9…),
  plus ⇧⌘C to copy the page address, which shows "Link Copied" over the page, ⇧⌘R for reader
  mode and ⇧⌘2 for a screenshot.
- Menus show each command's first key, and ⌘T shows it beside each command.
- Agents and scripts: `shortcuts.list`, `shortcuts.set`, `shortcuts.remove`, `shortcuts.reset`.
  A key runs its command as you, so agents can only change keys of commands they may run themselves,
  without arguments, never take a key another command uses and never reset them all
  ([COMMANDS.md](COMMANDS.md#keyboard-shortcuts)). Saved in `Shortcuts.json`, only what changed.

## Look

- Built with the macOS 26 SDK, so on macOS 26 and later every system control, the Settings
  sidebar and toolbar use Liquid Glass. The command bar is a glass panel
  (`glassEffect`); on macOS 15 they fall back to a translucent material. The smoke test fails if
  the app is built with an older SDK.
- In the sidebar, the address pill, favorite tiles, the active profile and Restart to Update sit
  on interactive glass; the open favorite is tinted with the accent color. What's New is a glass
  card.
- Toasts stay longer for longer text, such as an error: from 1.6 seconds up to 5.
- Downloads, the command bar, toasts and What's New are glass cards; nearby glass (favorite tiles,
  the controls at the foot of the sidebar) is grouped in a `GlassEffectContainer`.
- Motion comes from one place (`BrowserUI/Motion.swift`): short springs (0.2–0.3 s, little
  bounce). New tabs grow in, closed ones fade out and the rest slide up; the selection glides
  between tabs, ⌘T results and profiles; ⌘T rises into place and sinks away; cards and bars slide
  in at the foot of the sidebar; toasts and Downloads drop in from the top. With Reduce Motion on, everything
  fades in place and the sidebar appears without sliding. The page card's corners round and square
  in step with the sidebar sliding in and out.
- A 2 pt accent line runs along the top of the page while it loads, with or without the sidebar.
  When the page is done it runs to the end, then fades. With square card corners (no sidebar) it
  spans the full width.
- With no tabs, the page card says "No Open Tabs" with the key for ⌘T, a New Tab button and
  Reopen Closed Tab (`tabs.reopen`, dimmed when there's nothing to reopen).
- Sidebar buttons (back, forward, reload, a tab's ✕, the private window's Close) light up under
  the pointer and darken while pressed. Reload turns into Stop while the page loads (`page.stop`).
- Accessibility: every icon button has a name; tab rows read their state (loading, asleep, opened
  by an agent) and have Close Tab and Favorite actions; ⌘T results are buttons and the selected one
  is read as the arrows move; the hidden sidebar is out of VoiceOver's and Tab's reach; selected
  rows get an edge with Increase Contrast. Tooltips show the person's own shortcuts.
- `-UXScreenshots YES` (debug builds) saves every main screen in Light and Dark; CI uploads them as
  `ux-screenshots`. Findings and their status: [audits/UX_AUDIT.md](audits/UX_AUDIT.md).
- The app icon is an Icon Composer file (`App/AppIcon.icon`): a fern frond unfolding, which
  macOS renders in Liquid Glass with dark, clear and tinted versions. See [BRAND.md](BRAND.md).

## Command bar

- ⌘T opens it for a new tab, ⌘L for the current one (prefilled with the address).
- It opens addresses, searches the web, switches to open tabs and runs every command.
- No blank tab is created until you pick something.
- It also finds pages you visited before (history), leaving out the ones already open.
- Ranking: [COMMANDS.md › Command bar](COMMANDS.md#command-bar-t).
- Esc clears what you typed, as in Spotlight; Esc on an empty field (or on the address ⌘L opened
  with) closes the bar.
- A command picked in ⌘T says what it did in a short toast over the page when its answer is one
  short sentence (like "History cleared."); lists and data stay quiet.
- A command that can't run, from ⌘T, a menu, a shortcut or a button, says why in a toast with a
  warning sign instead of beeping. Agents, MCP and the `koru` CLI still get the error as before.
- Close ⌘T by mistake (Esc or a click outside) and open it again within a minute: what you typed
  is back, selected, so typing replaces it. That includes text the first Esc cleared.
- Many results scroll inside the bar, which never runs past the bottom of the window; the arrow
  keys scroll the selected row into view. Tabs and history show the site's icon and the address
  as host and path, without `https://`.
- An address pasted from an email or a document opens even with quotes or angle brackets around
  it, or wrapped over several lines. A search for "an exact phrase" keeps its quotes.
- No autocorrect in the field.

## Search by meaning

- ⌘T also finds pages by what they're about, not only by the words in their title or address:
  "that article about sleep and memory" finds it even if the title says "The science of rest".
  A search in Spanish can find a page in English and the other way round.
- Related pages arrive a moment after the other lines, under them, marked with a sparkle, so the
  line you're on never moves. At most three; an open page shows as its tab.
- How: when a page finishes loading, Koru reads its title, description and the start of its main
  text (never a page with a password field) and keeps a fingerprint of its meaning in
  `SemanticIndex.bin`, per profile, on this Mac only. Pages already in history are added by title.
- The fingerprints come from Apple's on-device language models (Natural Language: the contextual
  model for Latin-script languages, or the sentence model while macOS fetches it). Nothing leaves
  the Mac. The model loads when ⌘T opens and is let go after a few idle minutes.
- Ranking mixes meaning and words: vectors are compared after taking out what all pages share
  (centered cosine), and the query's rare words that a page has (title first) add to its score.
  On the English and Spanish test set it shows the right page for 14 of 25 queries worded unlike
  the page (plain vectors: 6) and nothing at all for 10 of 10 unrelated queries: when it isn't
  sure, it stays quiet.
- Indexing runs in the background only while the Mac is plugged in, or idle for a minute on battery
  without Low Power Mode, and never while it runs hot. Typing in ⌘T never waits for it.
- Settings › General › Search by meaning (on by default), or `search.meaning`. Turning it off
  deletes every profile's index; clearing history clears it too. `search.meaningStatus` tells
  agents what's indexed and why indexing waits.
- Quality is measured on every macOS benchmark run with fixed English and Spanish pages
  ([PERFORMANCE.md](PERFORMANCE.md)).

## Natural-language commands

- Type what you want in ⌘T, in English or another language: "close all YouTube tabs",
  "clear my history". An **Ask Koru** row offers to do it; Return asks Apple's on-device model.
- While it thinks, the bar glows in Apple Intelligence colors and "Thinking…" shimmers; with
  Reduce Motion both stay still.
- One safe command runs at once. Anything that closes, clears or deletes, or more than one
  command, shows a preview first (the tabs with their icons): Return runs it, Esc goes back.
  A confirmation follows, like "Closed 4 Tabs · ⇧⌘T Reopens".
- It works only on Macs with Apple Intelligence (Apple silicon, macOS 26 or later) and is free
  and private: nothing leaves the Mac. Elsewhere the row never appears.
- Settings › General › Natural-language commands turns it off (`settings.naturalLanguageCommands`).
- It's the command `commandBar.ask`. Agents don't get it: they already call the real commands.

## History

- Each profile keeps the pages it visited (web pages only) in `History.json`, on this Mac only.
- Up to 5,000 pages, most recent first; a reload within 30 seconds isn't another visit.
- ⌘T "Clear History" forgets them. Agents can search history (`history.search`) but not clear it.

## Tabs and hibernation

- Pages draw (layout, paint, animation frames) about 60 times a second on 120 Hz displays, like
  Safari; scrolling stays at 120 Hz. A heavy page does half the work and uses less battery.
- Tabs are saved per profile and restored at launch. A tab's web view is created only when the
  tab is first shown.
- Tabs unused for 15 minutes (Settings › Performance, `settings.hibernation`) release their
  web view and reload when you come back. Tabs playing media or using the camera, microphone or
  screen are kept awake. Sleeping tabs look dimmed in the sidebar.
- A tab with text you typed and haven't sent (a form field, a reply box) stays awake.
- Sites that keep your sign-in in the tab itself (`sessionStorage`, like Microsoft 365) stay
  signed in after a nap: the storage is kept in memory while the tab sleeps, never on disk, and
  put back when the same site loads in that tab again (within 15 seconds of waking, only into
  an empty storage). Closing the tab forgets it.
- At most 30 tabs a profile stay awake: past that, the least recently used go to sleep first. When
  macOS reports low memory, tabs unused for a minute sleep right away; when it's critical, every
  tab not on screen does (still sparing ones playing media). Turning hibernation off turns all of
  this off.
- ⌘W closes, ⌘⇧T reopens, ⌃Tab and ⌘1–⌘9 switch ([Tab keys](features/tab-keys.md)).
- The tab you switch to scrolls into view in the sidebar.
- Clicking, closing and dragging tabs in the sidebar runs the same commands as the keyboard and
  agents (`tabs.select`, `tabs.close`, `tabs.move`); so do favorites and profiles.
- Each tab keeps its back and forward history across restarts, naps and ⌘⇧T, in one file a tab
  in the profile's `TabHistory/` folder (WebKit's own saved state, at most 512 KB a tab). Only
  tabs whose page changed are written, off the main thread, and a tab's file is read when its
  page is first shown. An older `TabHistory.json` is moved to the folder once.
- Links opened from a page (⌘-click or a new window) go right below it, in the order you
  opened them. Close one you went to straight away and you're back on the page that opened it;
  after using another tab, closing picks the tab you used last.
- ⌘⇧T puts the tab back where it was in the list. ⌘Z does it too (Edit › Undo Close Tab) when
  nothing typed in the page is waiting to be undone, like Safari. Agents' closes aren't undoable.
- Press and hold Back or Forward, or right-click it, to list the tab's earlier or later pages,
  nearest first (at most 20, like Safari). ⌘T offers each as "Back to…" or "Forward to…"
  (`page.goToHistory`); `page.history` lists them as JSON for agents and scripts.
- Pointing at a link shows its address in a small pill at the bottom of the page, after 0.25 s,
  so sweeping across a page shows nothing. It follows the pointer from link to link at once and
  lingers 0.2 s between links, so it never flickers; it moves to the other corner when the pointer
  is over it and never takes clicks. The site part is shown as is, never decoded, so a link
  can't pass for another site; `javascript:` links show nothing. Timing: `LinkPreview`.
- Media keys and Control Center's Now Playing control the media that played last, in any tab
  (WebKit's own Now Playing, which Koru leaves in charge). Koru follows the same tab
  (`MediaFocus`): ⌘T "Play or Pause Media" (`media.playPause`) pauses or resumes it and
  "Go to Tab Playing Sound" (`media.showPlaying`) switches to it, in any profile. Muted videos
  don't count; agents' tabs never take over.

## Split view

- Two tabs side by side in the page area, each in its own rounded card.
- ⌘\\ opens it with the tab you used last (or ⌘T → "Split View"). ⌥⌘\\ closes it. Click a side,
  or press ⌃⌘\\ (`split.focusOther`), to focus it. Drag the gap between them to resize
  (20–80 %). `split.swap` swaps the sides.
- ⌥-click a tab in the sidebar (or right-click › Open in Split View) to show it beside the current one, like Arc.
- Selecting another tab shows it alone; selecting either split tab brings the split back.
  Closing either tab ends the split.
- Both visible tabs stay awake (no hibernation). The split is saved with the profile's tabs.
- The split commands are user-only: agents can't change your screen.

## Screenshots

- ⇧⌘2 or ⌘T "Take Screenshot" (`screenshot.capture`) dims the page: drag over an area, or switch
  to Element, hover to highlight one and click it. A small glass control at the top picks Area,
  Element or Full Page; Esc cancels.
- The picture goes to the clipboard as a PNG at the screen's resolution, and "Screenshot Copied"
  shows for a moment. ⌘T "Copy Screenshot of Full Page" (`screenshot.copyPage`) takes the whole
  scrolling page in one go; very long pages are scaled down to stay a reasonable size.
- Agents and `koru` say what to take: `mode=area` with `x`, `y`, `width`, `height` (CSS pixels),
  `mode=element selector=…`, or `mode=page`. They work on the agent's own tab, copy to the
  clipboard too and return the PNG.

## Favorites

- A grid of up to 12 sites above the tabs, per profile. ⌘D adds or removes the current site.
- Clicking a favorite switches to its open tab if there is one, otherwise opens it. A dot under
  the icon shows its tab is open, a spinner that it's loading; the tooltip gives the title and site.
- Right-click › Remove from Favorites, or `favorites.remove`, removes one.
- A favorite owns its tab, like a pinned tab: the tab lives in the tile and not in the tab list,
  so it never shows twice. Adding a favorite from a tab moves that tab into the tile; an open tab
  on the same site is taken over on the first click. Removing the favorite puts the tab back in the list.
- Drag a tab up out of the list to make it a favorite: the favorites light up, the tab turns into a
  tile under the pointer and a caret shows where it will land. Pages already in favorites, new tabs
  without a page and a full grid (12) aren't taken.
- With no favorites yet, one dashed tile says "Drag a tab here" with the ⌘D key; it is the drop
  target, and a click adds the current tab. Private windows, which can't add favorites, don't show it.

## Reordering

- Drag tabs, favorites and profiles in the sidebar to reorder them. The others make room as you
  drag, and the trackpad taps lightly at each new place and when you drop.
- The same from agents and the command line: `tabs.move`, `favorites.move`, `profiles.move`.
- ⌃1…⌃9 follow the profiles' order.

## Profiles

- Each profile has its own cookies, sign-ins and website data (a separate WebKit data store),
  tabs and favorites.
- ⌃1–⌃9 switch, ⌥⇧⌘N creates one. Settings › Profiles renames, changes the symbol or deletes
  (deleting removes its website data).
- Export saves tabs, favorites and the profile's name to a JSON file; import adds it as a new
  profile. Sign-ins and cookies never leave the Mac.
- Sites that always open in a profile: ⌘T "Always Open Site in Profile" on the site, or
  Settings › Profiles. A rule covers subdomains; the most specific one wins. Clicked links,
  typed addresses and links from other apps (Koru as default browser) open in a new tab of that
  profile and switch to it. Searches, popups such as sign-in windows and agents' tabs stay where
  they are. A popup that closes itself, like a sign-in window when it's done, closes only
  its tab and returns to the page that opened it. Rules live in `SiteProfileRules.json`; deleting a profile drops its rules.

## Import from Arc, Chrome and Safari

- A card at the bottom of the sidebar offers it until you import or close it; ⌘T "Import from
  Arc", "Import from Chrome", "Import from Safari" and the `import.*` commands do the same.
- **Arc:** each space becomes a profile (or, with `spacesAs=folders`, one profile per Arc
  profile with a folder per space). Pinned tabs keep their nested folders, which show as headers
  in the tab list; open tabs come after them. Favorites (Arc's top grid) go to every profile made
  from that Arc profile. History, bookmarks and sign-ins come from the Arc profile the space uses.
- **Chrome:** each Chrome profile becomes a Koru profile with its history, bookmarks and
  sign-ins. **Safari:** one profile with history, bookmarks, Reading List and sign-ins; Koru
  needs Full Disk Access (it opens that page of System Settings when it's missing).
- Sign-ins: Chrome and Arc encrypt cookies with a key in the login Keychain ("Arc Safe Storage").
  macOS asks once whether Koru may read it; the key is used in memory for that import only. Cookies
  go straight into the new profile's WebKit data store; results show counts, never values.
- Only you can import: agents can't run `import.*` (they would trigger the Keychain prompt and
  read every sign-in). Imported cookies are kept like the ones you make in Koru, in the
  profile's WebKit data store, no longer under the other browser's Keychain key.
- Koru reads those folders through a read-only sandbox exception limited to them
  (`security/entitlements.txt`).
- Bookmarks are searchable from ⌘T like history (`ProfileLibrary.bookmarks`, up to 20,000).
  The other browser's files are copied before reading and never changed.
- When Koru still has its one empty profile, the first imported profile takes its place.
- Names already taken get the browser's name: "Work (Arc)".

## Dark pages

- Optional feature, on by default (Settings › Features, `features.toggle`).
- **Automatically darken light pages** (Settings › Features, under Dark pages; `darkPages.auto`, on
  by default): while the Mac is in Dark Mode, a page whose background is light is drawn dark.
  Pages that are already dark, or that switch to dark on their own, stay as they are. The page's
  background is checked when it loads (five points of the screen, by luminance) and again after it
  finishes, for pages drawn by scripts.
- **Dark Mode for This Site** (⇧⌘D, View menu, ⌘T, `darkPages.toggleForSite`): switches the site you're
  on to the opposite of what it shows now, and remembers it: always dark, or never darkened, whatever
  the automatic setting and the Mac's appearance say. It covers subdomains; the most specific
  site wins. The open page changes right away, with no reload (a page opened before Dark pages was on gets the script then), and so do other open tabs of the site.
  `darkPages.resetSite` hands the site back to the automatic setting. The key can be changed in Settings › Keyboard Shortcuts; ⌥⌘D isn't the default because
  macOS keeps it for showing and hiding the Dock.
- Sites found light are remembered for 7 days, so the next visit is dark before the page paints,
  without a white flash. The choices live in `Features/dark-pages/Settings.json`, what was found in
  `Detected.json` (the last 1,000 sites).
- `darkPages.status` tells agents whether the page is dark and why.
- Runs Dark Reader (MIT, bundled minified with its license) in its own script world, so pages can't see it.
  It's only added to pages while one can be dark: the Mac in Dark Mode, or a site set to dark. In Light Mode
  pages load without it; switching the Mac to Dark Mode adds it to open pages without a reload.

## Ad blocker

- Optional feature, on by default (Settings › Features, `features.toggle adblock`).
- Blocks ads and trackers with [EasyList and EasyPrivacy](https://easylist.to), converted to WebKit
  content rules. WebKit applies them before a request is made, with no JavaScript in the page.
- The lists are downloaded on first launch (not bundled; they have their own licenses), kept in
  the app's folder and downloaded again when older than 4 days. Compiled rules are reused at launch.
- ⌘T **Block or Allow Ads on This Site** (`adblock.toggleForSite`) turns blocking off for a site
  and its subdomains, for every profile, and reloads the page. `adblock.status` reports the state.
- A small shield and number by the address show about how many ads and trackers were blocked on
  the page; it starts again at each page load (`blockedOnPage` in `adblock.status`). The count is
  an estimate: WebKit doesn't report what its rules block, so a script in the ad blocker's own
  world collects the addresses the page's elements and resource timing ask for, and Koru checks
  them against the lists' plain `||host^` filters. Requests a page's scripts make with `fetch` or
  `XMLHttpRequest`, and path-only filters, aren't counted.
- Hiding rules for every site are kept only when they name a class or an id (`##.ad`, `##div#banner`).
  Others (`##a[href*="ads."]`, `##div > span`) would be tested against every element of every page on
  each change, which made DOM-heavy pages about 30% slower; they still apply on the sites a list
  names. Network blocking, which stops most ads, is unchanged.
- Filters WebKit can't express (scriptlets, extended CSS, regex filters) are skipped. If WebKit
  refuses a rule, the part of the list holding it is dropped and the rest still blocks.

## Reader mode

- Optional feature, on by default (Settings › Features, `features.toggle reader`).
- ⇧⌘R or ⌘T **Reader Mode** (`reader.toggle`) shows the current page as a clean article: title,
  byline and text in the system font at a comfortable width, light or dark with the Mac. Again
  reloads the original page. Pages without an article stay as they are and the command says so.
- Runs Mozilla's Readability (Apache-2.0, bundled with its license) only when asked, in its own
  script world, so pages can't see it.

## Cookie banners

- Optional feature, on by default (Settings › Features, `features.toggle cookie-banners`).
- Rejects cookie consent banners with [DuckDuckGo Autoconsent](https://github.com/duckduckgo/autoconsent)
  (MPL-2.0, bundled with its license; rebuilt by `scripts/update-autoconsent.sh`). It clicks the
  "reject" path when the banner has one and hides the banner when it doesn't. Also inside frames.
- Runs in its own script world. Some consent tools can only be answered through their own page
  API; for those Autoconsent asks Koru to run one of its fixed snippets in the page.
- Koru keeps the rules and gives each frame only the ones for its address, so a page never parses
  the rules of every site.
- ⌘T **Reject or Allow Cookie Banners on This Site** (`cookieBanners.toggleForSite`) leaves a site
  and its subdomains alone, for every profile, and reloads the page. `cookieBanners.status` lists
  what was rejected since launch.

## Agents (MCP)

- Claude, Claude Code and Codex connect from Settings › Agents or ⌘T **Connect …**, and then
  can run every command an agent may run: open, read and close tabs, go back, list favorites…
- Agents work in their own background tabs, marked ✦. Your tab never changes under you.
  Those tabs run at full speed while off screen, but only while an agent works: about a minute
  after the last agent command they're throttled like your own background tabs, and run again
  when an agent starts. Popups they open are throttled like any other tab.
- **Follow** shows what the agent does, live. **Stop** pauses it until you resume.
- **Several agents at once.** Each connection gets its own tab, so Claude Code and Codex (or two
  Claude Code windows) work side by side without stepping on each other. The line above the
  profiles says "2 agents working"; **Follow** shows the one that acted last; **Stop** pauses all.
- **Agent profile.** Settings › Agents › **Agents work in** (or ⌘T **New Profile for Agents**)
  gives agents a profile of their own: their tabs, cookies and sign-ins stay there, and yours
  stay out of reach. It keeps a ✦ in the profile switcher; **Follow** switches to it. Default:
  the active profile.
- **Shared sign-ins.** Nothing is shared by default. Settings › Agents › **Sign-ins agents can
  use** (or ⌘T **Share Sign-In with Agents** on the site, `agents.shareSignIn`) picks sites whose
  cookies are copied from one of your profiles into the agents' profile, so agents are signed in
  there and see nothing else. A site covers its subdomains (`github.com` covers `api.github.com`),
  but not its parent domain: when a sign-in lives on the parent (Google's on `google.com`), share
  that. The copy is refreshed when agents start working, when their profile changes and with
  **Sync Now** (`agents.syncSignIns`); signing out in your profile signs them out at the next sync.
  **Stop Sharing** (`agents.unshareSignIn`) deletes those cookies from the agents' profile. Only
  you can share or stop sharing; no command returns cookie values. Only cookies are copied: local
  storage and IndexedDB aren't, so a few sites that keep their sign-in there won't carry over.
  The list lives in `SharedSignIns.json`; deleting a profile drops the sites shared from it.
- Agents can find, click, type into and scroll page elements, press keys (Enter, Tab, arrows,
  shortcuts like cmd+a), wait for something to show or go away, and take screenshots, in their
  background tabs, without taking focus or moving your view. They reach inside iframes, also
  from other sites (like cookie banners), and inside web components' open shadow roots.
- Clicks and typing are real input where WebKit takes it, so sites that ignore made-up events
  respond. Koru checks each one landed, and falls back to events made in the page otherwise.
- Agents never see what a password field holds.
- Agents see a page as a short outline with refs to act on (`page.snapshot`) or its text
  (`page.read`), a slice at a time, so a long page doesn't fill their context. Text a person
  can't see, where instructions hidden for agents tend to be, is left out, and what the page
  says comes marked as the website's, not yours.
- Local only, one token per app, revocable. Details: [COMMANDS.md › MCP server](COMMANDS.md#mcp-server).
- **ChatGPT** connects from ⌘T **Connect ChatGPT** through a Cloudflare quick tunnel you start
  in Terminal (`cloudflared`, no account). Koru copies the connector address, with a secret in
  it, and Settings › Agents shows it with a warning: anyone with the address can control the
  agent profile. Off by default; turns off after an hour, on quit, or with **Disconnect ChatGPT**.
  Details: [COMMANDS.md › ChatGPT](COMMANDS.md#chatgpt).

## Command line

- `koru` (inside the app) runs any command from Terminal: `koru tabs.open example.com`.
  See [COMMANDS.md › Command line](COMMANDS.md#command-line).

## Updates

- Sparkle checks every hour and downloads in the background. Updates are verified with an
  EdDSA signature.
- A downloaded update installs when you quit. Koru never restarts on its own and shows no
  dialog: a quiet "Restart to Update" line appears above the profiles (⌘T "Restart to Update").
  It lights up under the pointer and when pressed.
- The first time Koru opens after an update, confetti bursts from the bottom corners of the
  window and falls away in a few seconds. Never on a first install or a relaunch of the same
  build, never in the way of a click, and not at all with Reduce Motion on.
- After an update, a "What's New" glass card at the bottom of the sidebar shows the new lines
  from `RELEASE_NOTES.md` until you close it: the build and its date, then the lines grouped
  under New, Improved and Fixed, each in full width. The sidebar is where Koru tells you
  things; nothing covers the page. ⌘T "What's New" shows it again.
- "All Release Notes" on the card, or ⌘T "Release Notes", opens every build's notes in a
  glass panel, newest first, with a link to GitHub. Esc or a click outside closes it.
  The same lines are the body of each GitHub release; each build's section carries the day it
  shipped (`_2026-12-16_` under the heading).
- One number per build, and it is the version: Koru 21, Koru 22… Nightly gets every build;
  Stable gets the builds we promote after testing them, the very same files.
- Settings › Updates chooses **Stable** or **Nightly**.
- Without an Apple Developer ID the app is signed ad-hoc; the release re-signs Sparkle the same
  way and launches the published zip before publishing it.

## Find, print and save as PDF

- ⌘F (Edit › Find, ⌘T **Find in Page**, `page.findText`) shows the system find bar at the top of
  the page, which moves down to make room. WebKit searches and highlights as you type. ⌘G and ⌘⇧G
  (`page.findNext`, `page.findPrevious`) go to the next and previous match; Esc or Done closes it.
  `page.findText text=…` fills the bar and answers whether the page has the text, as JSON.
- Agents use `page.findText` with text in their own tab: it selects and scrolls to the match and
  shows no bar. Next and previous are for the find bar only.
- ⌘P (File › Print…, `page.print`) opens the print panel as a sheet on the window. Its PDF menu
  saves paged PDFs. People only: agents can't open panels.
- File › Share… (`page.share`, also in ⌘T) opens the macOS share menu for the page's address at
  the top of the page: Mail, Messages, AirDrop, Notes and more. Blank tabs and Koru's own pages can't be shared.
- A page's own Print button (`window.print()`) opens the same panel. Pages that aren't on
  screen can't open it, and a page can't bring Koru in front of another app to print.
- File › Save as PDF… (`page.savePDF`) saves the whole page as one PDF, through a save panel that
  starts in Downloads, or straight to `path`. Agents may save too, but only inside the Downloads
  folder (a file name, or a path inside it; by default the page's title; a name already taken gets a number):
  a path from an agent could otherwise overwrite any file Koru can reach.
## Feedback

- ⌘T "Send Feedback" (also Help › Send Feedback…) opens a small sheet: pick **Bug**, **Idea** or
  **Other**, write a title and what happened, and optionally attach a screenshot of the page in
  front, previewed first.
- "Continue on GitHub" opens the GitHub page already filled in, in a new tab, and you post it
  there. A bug becomes an issue from the bug form; an idea goes to Discussions › Ideas, where
  others can vote; anything else to Discussions › General.
- Koru adds only its version and channel and the macOS version. Never the page's address, the
  profile or anything about you. There's no server and nothing is sent until you post it.
- An address can't carry a picture, so the screenshot goes on the clipboard and the form asks
  you to paste it with ⌘V. Very long text is cut to fit an address.
- `app.feedback` with `text` skips the sheet. Agents get the filled-in address as JSON and
  nothing opens on screen.

## Site information (the lock)

- The lock before the address shows the site's information; a click no longer opens the
  address for editing. ⌘T "Site Information" (`site.info`) does the same.
- The lock tells the connection apart: secure (HTTPS), partly secure (HTTPS page with HTTP
  parts), **Not Secure** (plain HTTP, in orange) and **Not Private** (a certificate WebKit
  refused, in red). Pages on this Mac or the local network show no warning.
- The popover shows who the certificate was issued to and by, and until when; "Show
  Certificate" opens the system certificate viewer (`site.certificate`).
- It counts the site's cookies in this profile and clears its cookies and data after asking
  (`site.clearData`). It switches the ad blocker for the site and shows when the site uses the
  camera or microphone.
- Invalid certificates are always refused; there's no way to continue anyway.
- Agents get the same facts from `site.info`, and can only open `http` and `https` addresses.
- The popover lists its sections plainly, separated by lines, and shows the site's permissions
  (Ask, Allow or Block), like Settings › Websites. Clearing data says what it cleared.

## Site permissions

- Sites ask before using the camera, microphone or location (location on macOS 27 and later) or
  showing notifications. Koru shows a sheet on the page: **Allow** or **Don't Allow**, with
  **Remember for this website** on by default. A choice that isn't remembered lasts until Koru quits.
  Return answers **Don't Allow**: a page can ask while you're typing in it, so allowing takes a click.
- Choices belong to the profile. Settings › Websites lists the current site and every site with
  a choice, each with Ask, Allow or Block. ⌘T **Allow Camera on example.com** (`permissions.set`)
  and **Reset Permissions for This Site** (`permissions.reset`) do the same.
- A page that isn't on screen, like an agent's background tab, is never asked: it's refused
  unless you allowed the site. Agents can list permissions but not change them.
- Blocking the camera or microphone stops it at once on that site's open tabs.
- Screen sharing (`getDisplayMedia`) shows macOS's own picker, where you choose a screen or a
  window, or cancel. It isn't remembered, like in Safari. Tabs nobody sees (agents) can't share.
- Sites that ask for a password before the page (HTTP sign-in: routers, NAS, intranets) get a
  sheet with user name and password, kept until Koru quits. It warns when the connection isn't secure.

## Web notifications

- Pages get the standard `Notification` API. An allowed site's notifications show in macOS, with the
  site as subtitle, grouped by site; one with the same tag replaces the last. Clicking one brings its
  tab forward and runs the page's `onclick`.
- They work while the site's tab is open, even in the background. Push messages with the tab closed
  need service worker push, which WebKit doesn't offer to other apps. See [FEATURE_GAPS.md](FEATURE_GAPS.md).
- The first site you allow makes macOS ask once whether Koru may show notifications.
- Only secure pages (HTTPS, or HTTP on this Mac) can ask or notify, checked in Koru itself, so an HTTP
  page that someone on the network rewrote can't. Titles and bodies lose invisible and direction
  characters, and a site can only replace or withdraw its own notifications.

## Watched pages

- Koru checks a page for you and sends a macOS notification when something you asked for happens:
  ⌘T "Watch This Page for Changes", or type "watch" and a condition, like "watch price below 80",
  "watch back in stock", "notify me when it says 'Tickets on sale'" (`watch.add`). Without a
  condition, any change counts. Clicking the notification opens the page.
- Clear conditions are read by rules, with no AI: a price that drops, rises, changes, or goes below
  or above an amount (in $, €, £, ¥ and other currencies, either decimal style), back in stock, or
  text that appears. Anything else, like "a new episode is out", is judged by Apple's on-device
  model (macOS 26 with Apple Intelligence), only when the page changed; the page text is never sent
  anywhere. Without the model, any change counts for those.
- A watch with a condition stops once it's met; one without keeps telling you about changes.
  `watch.list` says when each page was last checked; ⌘T "Stop Watching …" ends one; "Check Watched
  Pages Now" (`watch.check`) doesn't wait.
- Light on the battery: macOS schedules the checks (every 15 minutes at most, later on battery or
  when the Mac is busy). Each page is checked every hour by default (`everyMinutes`, 15 to 1440),
  loads once in a hidden, silent web view with the profile's sign-ins, gives up after 30 seconds and
  is thrown away. Pages that fail are retried less often. Clocks and "5 minutes ago" lines don't
  count as changes. Checks run only while Koru is open. At most 50 watches.
- Agents can watch pages too (`watch.*`), in the agent profile. Private windows can't watch pages.

## Private browsing

- Private works like a temporary profile: hover the profile icons at the foot of the sidebar and an
  eye icon appears next to them; click it, or press ⌘⇧N (File › New Private Window, ⌘T **New Private
  Window**, `private.open`), and the window turns private. The sidebar is tinted and a **Private** badge takes the place of the profile icons.
- A private window has its own in-memory website data store (`WKWebsiteDataStore.nonPersistent()`):
  cookies, sign-ins and site data from your profiles aren't there, and its own never reach them.
- Nothing is written to disk: no Session.json, no history, no Permissions.json, no site icons (they
  are fetched without cookies or cache and kept in memory). Downloads work and save to your
  Downloads folder, but they are never written to the downloads list on disk. Permission
  choices last until you leave. Sites can't show notifications. Favorites, profile switching and the
  ad blocker's per-site switch are refused, since they would write the private site into a profile.
- Agents never see it: `tabs.list`, `page.read` and the rest keep working in the profiles behind it,
  and `history.search` and `permissions.list` answer from the active profile. Follow doesn't leave
  the private window. Private browsing isn't a profile and isn't in Profiles.json.
- **Close** on the badge, ⌘T **Close Private Window** (`private.close`), ⌘W with no tab left or closing
  the window discards every private tab, cookie and permission and shows your profile again.
  Quitting discards it too: a private window is never restored.
- Why a mode of the main window rather than a second window: Koru has one window and one model,
  and the window shows one session. Swapping that session for a temporary one reuses the sidebar,
  command bar, split view and features unchanged; a second window would need multi-window support
  first. Your profile's tabs are waiting, untouched, when you leave.

## Default browser and developer tools

- Settings › General shows whether Koru is the default browser, with **Make Default**
  (`app.makeDefaultBrowser`, also in the Koru menu). macOS asks to confirm.
- The Web Inspector is WebKit's own, the same as Safari's: Elements, Console, Sources with the
  debugger, Network, Timelines, Storage, Graphics, Layers and Audit. Chrome's DevTools only work
  with Chrome's engine.
- Right-click › **Inspect Element**, Develop › Inspect Element (⌥⌘I) or ⌘T (`page.inspect`) opens it;
  Develop › Show JavaScript Console (⌥⌘C, `dev.showConsole`) opens it at the console.
- Develop menu: user agent for this site (`userAgent.setForSite`), Empty Caches (⌥⌘E,
  `dev.emptyCaches`), Reload Page.
- Agents read a tab's console with `page.console`: the latest 300 lines and uncaught errors per tab,
  in memory only, filtered by level. Pages that log more than 100 lines a second are cut short,
  also when they write to Koru's console bridge themselves, and each line keeps at most 2,000
  characters (500 for its script name).
- Develop › Responsive Design Mode (⌥⌘R, `dev.responsive`) shows the tab at an iPhone size, centered;
  `device` picks iPhone SE, iPhone Pro Max, iPad or iPad landscape, or `width` and `height`. iPhones also
  get mobile pages (iPhone Safari's user agent). Develop › Disable Caches (`dev.disableCaches`): every
  page loads fresh until you quit (the Web Inspector's Network tab has its own switch while it's open).
- Agents read what a tab loaded with `page.network`: address, type, timing, size, cache and status,
  from the page's resource timing (other sites hide sizes without `Timing-Allow-Origin`).

## Web compatibility

- Koru presents as the Safari of this Mac (read from Safari, else from the macOS version), so
  sites don't call it outdated. Details in [WEB-COMPATIBILITY.md](WEB-COMPATIBILITY.md).
- Settings › General › Browser identity, `userAgent.set` and `userAgent.setForSite` present as
  the latest Chrome, Firefox or Edge, everywhere or on one site (and its subdomains). The version is
  worked out from the release calendar, offline. The page reloads to pick it up.
- When a page can't load or keeps crashing, Koru shows its own error page: see
  [Error pages](features/error-pages.md). Links to other apps (mailto:, zoommtg:...) open those apps.

## On-device AI (Apple Intelligence)

- ⌘T **Summarize Page**, **Translate Page** and **Ask About This Page…** use Apple's on-device
  model (Foundation Models, macOS 26). It's free, needs no key or account, and nothing leaves the
  Mac: the model ships with macOS and runs on its Neural Engine. Koru adds nothing to download.
- Needs a Mac with Apple silicon and Apple Intelligence on. Otherwise the commands don't appear
  in ⌘T, and Settings › Features says why (`ai.status` for agents).
- The answer streams into a Liquid Glass card in the page's top corner. While the model works,
  the card's edge glows in Apple Intelligence's colors and a line says what it's doing ("Reading
  part 2 of 5"); new words fade in as they arrive. Stop, Copy and Close are on the card and in ⌘T
  (`ai.stop`, `ai.copy`, `ai.close`); Esc closes it.
- With text selected, Summarize and Translate work on the selection.
- Long pages: the model reads about 4,000 tokens at once, so a long page is summarized part by
  part, then the notes are combined (up to 12 parts; the card says when it stopped early).
  Translations go part by part and stream in order. Questions get the passages that match them
  best, plus the page's opening.
- Ask: type a question in ⌘T ending in "?" and it's offered as **Ask About This Page**. The card
  keeps a field for follow-ups, which continue the same conversation about that page. Without a
  question the card opens with a field and a few starters.
- Translate goes to your language, or to English when the page is already in yours
  (`ai.translate language=fr` for another).
- The card belongs to its tab: switching tabs hides it, coming back shows it, closing the tab
  stops it. It runs only when asked; at rest it costs nothing.
- Off in Settings › Features (`features.toggle feature=page-assistant`).
## HTTPS first

- An `http://` address Koru loads (typed, from ⌘T, a restored tab, an agent's `tabs.open`) is tried
  over HTTPS first, as Safari and Chrome do. If no secure connection can be made (nothing answers,
  or nothing speaks TLS), the page loads over HTTP and that site stays on HTTP until Koru quits. An
  HTTPS address that redirects back to HTTP counts the same. A certificate error is shown, never
  silently downgraded. Private windows keep their own list and forget it when they close.
- Links and redirects a page starts are left as the page sent them: Koru re-issuing them would make
  them the browser's own requests, with SameSite=Strict cookies.
- Local names and addresses (localhost, `.local`, `192.168…`, single-word names) and ports other
  than 80 load as they are. Going back and forward doesn't upgrade.
- On by default: Settings › General or `settings.httpsUpgrade`.

## Privacy and security

- How the app is protected, and what's missing: [SECURITY.md](SECURITY.md).

- App Sandbox and hardened runtime. No telemetry, no account, no server of our own.
- Pages can't open windows without a click; non-web content isn't displayed.
- The helpers Koru adds to pages (console capture for agents, web notifications) use names that
  change every launch, so a site can't look for them to tell that you use Koru.
- What Koru promises, and how to check it: [PRIVACY.md](PRIVACY.md); the full review:
  [audits/PRIVACY_AUDIT.md](audits/PRIVACY_AUDIT.md).
- Tracking parameters come off every address before it loads: ad click ids (`fbclid`, `gclid`,
  `msclkid` and others, [LinkTracking.swift](../Packages/BrowserCore/Sources/BrowserCore/LinkTracking.swift))
  and campaign tags (`utm_*`). Back and forward keep what was there.
- Global Privacy Control (`Sec-GPC: 1`, `navigator.globalPrivacyControl`) on macOS 27 and later.
- Site icons load with Safari's user agent, without cookies and without a shared cache. Icons
  from a private window stay in memory. History › Clear forgets them too.
- ⌘T **Clear Cookies and Website Data** (`privacy.clearWebsiteData`, optional `site`) signs you
  out and forgets what sites stored in the active profile; open pages of those sites reload.
  Also in Settings › Websites › Website Data, with Clear History. Other profiles keep theirs.

## Crash reports

- macOS delivers crash and hang diagnostics through MetricKit, usually the day after. Koru keeps
  the last 20 in its own container, with versions, the kind of failure and the call stack only:
  no addresses, titles, page content, file paths or profile names.
- Freezes show up right away: while Koru is the active app, a background queue checks about once a
  second that the main thread answers. One that takes half a second or more is kept as a report
  like "Freeze 1.2 s after tabs.open" (at most 10 a launch, no call stack; macOS's own report with
  the stack follows a day later), logged, and marked as a "Freeze" signpost for Instruments.
- ⌘T **Show Crash Reports** (`diagnostics.list`) lists them. **Report a Crash**
  (`diagnostics.share`) opens a new GitHub issue filled in with one report, for you to read and
  submit; nothing is sent by itself. **Delete Crash Reports** (`diagnostics.clear`).
- Settings › Privacy lists the same reports, newest first: open one to read its full text, Share
  runs `diagnostics.share` for it, and Delete All runs `diagnostics.clear`.
