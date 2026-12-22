# UX, design and accessibility audit

Done 2026-12-16 on main at Koru 41, as an Apple design reviewer would: macOS 26/27 HIG, Liquid
Glass, [DESIGN.md](../DESIGN.md) and [BRAND.md](../BRAND.md). Three passes ran side by side:
visual design, accessibility and localization, and flows and states. Paths are relative to
`Packages/BrowserKit/Sources/`.

Findings are ranked by how much a person would notice them. **Status** says where each one stands:
`Open`, `PR` (the PR that fixes it), or `Elsewhere` (another open PR covers it). Keep this file
current: when a PR fixes a finding, change its status in the same PR.

Screenshots of every main screen, in Light and Dark, come from CI: see
[Screenshots](#screenshots).

## P0: a reviewer would notice in the first minute

| ID | Finding | Where | Fix | Status |
|---|---|---|---|---|
| UX-01 | **No first run.** A new user gets a grey card and a floating search field. No welcome, no default-browser ask, no import, nothing that says ⌘T is also the command palette. | `BrowserWindowController.swift:45`, `BrowserLayoutView.swift` `EmptyPageView`, `BrowserModel+WhatsNew.swift:9` | A Welcome card in the sidebar slot What's New uses (the sidebar talks to you): Make Default, Import, Connect an Agent, "Press ⌘T for anything". Every button runs a command. | Done: the welcome tour (`onboarding.show`, #59) imports from another browser (#55) and asks to make Koru the default browser (#36). |
| UX-02 | **No empty state** when the last tab closes or a profile has no tabs: blank grey, no copy, no action. | `BrowserLayoutView.swift` `EmptyPageView` | `ContentUnavailableView` "No Open Tabs" with the live ⌘T key and Reopen Closed Tab. | #59 |
| UX-03 | **Command bar results are silent for VoiceOver.** Rows are tap-only views; arrow keys move a highlight nobody hears; the click-catcher behind is an element. | `BrowserUI/CommandBarView.swift` | Rows combined into buttons with `.isSelected`, the catcher hidden, the bar modal, the selected row announced. | #59 |
| UX-04 | **Tab rows don't say their state.** Loading, asleep and opened-by-an-agent are visual only; no button trait; no close action unless hovered. | `BrowserUI/TabRow.swift` | Label, value ("Loading, Asleep, Opened by an agent"), button trait, named actions Close Tab, Copy Link, Favorite. | #59 |
| UX-05 | **Icon-only buttons have no name.** `.help` is help text on macOS, so VoiceOver reads "chevron left", "x mark". | `SidebarView.swift` top row, `WhatsNewCard`, `DownloadsPanel`, Settings remove buttons | `.accessibilityLabel` from the same string as the tooltip. | #59 (sidebar, tabs, Downloads); #71 (Settings). What's New close button: #46 |
| UX-06 | **The selected tab is darker than the sidebar in Dark Mode.** `.background.opacity(0.85)` is near black in dark. | `TabRow.swift:49` | A fill that lifts in both modes (`.primary` at low opacity in dark, the white card in light), plus a border under Increase Contrast. | #59 |
| UX-07 | **The command bar is wider than the smallest window** (620 pt fixed, window minimum 520). | `CommandBarView.swift:67` | `maxWidth: 620` with 24 pt side margins. | #59 |
| UX-08 | **The app can't be translated yet.** No String Catalog in the repo, no `defaultLocalization`, `String(localized:)` looks in a bundle with no catalog; command titles are runtime keys Xcode never extracts. | `BrowserKit/Package.swift`, `MainMenu.swift`, `CommandBarView.swift`, `BuiltInCommands.swift` | Catalog per UI target with `bundle: .module`; a test that every command title and summary has a key. | PR #87: one catalog in the app, 11 languages, nightlies add new strings |
| UX-09 | **No Find on Page for people** (⌘F, ⌘G). The only `page.find` is for agents and has the same title. | `BuiltInCommands.swift` | Find bar on `WKWebView.find`. | Elsewhere (#36) |
| UX-10 | **Error pages are dead ends.** One button, Try Again, which can never fix a certificate error. No Go Back, Show Certificate, Clear Site Data or "search for this". | `BrowserCore/ErrorPage.swift`, `WebEngine/PageController.swift` | A secondary action per failure, each a command. | Done: Go Back, Search for, Show Certificate, Visit Anyway, Continue to HTTP Site, Clear Site Data (redirect loop). |

## P1: a power user notices in the first day

| ID | Finding | Where | Fix | Status |
|---|---|---|---|---|
| UX-11 | **Closed tabs are forgotten on quit** (and updates restart the app). ⇧⌘T does nothing after a relaunch. | `ProfileSession.swift:24` | Save recently closed next to `TabHistory.json`; Recently Closed list in ⌘T and History. | #222: saved per profile, cleared with history |
| UX-12 | **No visible load progress with the sidebar hidden**; with it shown only a mini spinner replaces the favicon. `estimatedProgress` is tracked and unused. | `TabRow.swift:71`, `PageController.swift:400` | 2 pt accent line on the page card's top edge. | #59 |
| UX-13 | **Only drag-reorder respects Reduce Motion**, and several springs run 0.3–0.35 s with bounce, longer than DESIGN.md's 0.15–0.25 s. | `SidebarView.swift:57`, `ToastView.swift`, `WhatsNewCard.swift`, `AgentStatusBar.swift`, `BrowserLayoutView.swift:146` | One `Motion` helper: 0.2 s, bounce ≤ 0.15, nil under Reduce Motion. | #59 |
| UX-14 | **Nothing adapts to Increase Contrast.** Selected and hover states are 6–10% fills. | `TabRow`, `CommandBarView`, `AgentStatusBar`, `SiteInfoPopover` | Border on selected rows when `colorSchemeContrast == .increased`. | #59 (tabs and command bar); #253 (the rest) |
| UX-15 | **The hidden sidebar is still there for VoiceOver and Tab**: it's moved off screen, never hidden. | `BrowserLayoutView.swift:131,137` | `isHidden` after the slide-out. | #59 |
| UX-16 | **Shortcut hints are typed into strings** and go stale when keys are rebound: "Hide Sidebar (⌘S)", "(⌃1)" in profile tooltips, Settings footers. The sidebar button also says Hide when it would show. | `SidebarView.swift:72`, `ProfileSwitcher.swift:49`, `SettingsView.swift` | Build them from `shortcutSymbols(for:)`. | #59 (sidebar and profiles); #253 (other footers, tooltips, messages; `SettingsView` footers open) |
| UX-17 | **Menus are thin; no Help menu.** A Help menu gives macOS's menu search for free. Missing Copy Link, Clear History, Stop, Site Information, profile names in the Profiles menu, Bring All to Front. | `MainMenu.swift` | Help menu with "Search Commands… ⌘T"; menus by command area. | Done: #71 (Help › Search Commands, Bring All to Front, Clear History…, Copy Link, profile names); View › Stop Loading and Site Information. |
| UX-18 | **Ranking in ⌘T is prefix and substring only.** "nt" doesn't find New Tab; no inline completion; no ⌘↩ / ⌥↩ modifiers; empty query shows only other tabs. | `BrowserCore/CommandBarSearch.swift:97` | Subsequence scoring with word-start and acronym bonuses; recent, closed and frequent sites when empty. | Done (`FuzzyMatch.swift`). |
| UX-19 | **Tab context menu is shallow**, and its Copy Link writes the pasteboard directly instead of running `tabs.copyLink` (breaks "everything is a command"). Stop calls the page directly; there is no `page.stop`. | `TabRow.swift:56`, `SidebarView.swift:77` | Context menu runs commands; add Duplicate, Close Others, Open in Split View, `page.stop`. | #159 |
| UX-20 | **Destructive actions don't ask**: Clear History (all of it), Disconnect Agents, Revoke. The 13th favorite fails silently. | `BrowserModel+Commands.swift:111,206`, `Favorites.swift:51` | Clear History… with a time range; confirmations; a toast for a full favorites row. | #229: Clear History… with a time range, Disconnect and Revoke ask (`agents.revoke`), full favorites toast |
| UX-21 | **Crash recovery reloads silently** although the backlog promises a notice. | `PageController.swift:555` | Toast "Page reloaded after it stopped working". | #229: toast "Page reloaded after it stopped working" |
| UX-22 | **Profiles are anonymous**: icons only, the name in a tooltip, "+" creates "Profile N" with no naming step. Risk of signing in to work in the wrong profile. | `ProfileSwitcher.swift`, `BrowserModel.swift:225` | Name beside the active icon; naming popover on +; profile colors (backlog). | #223: naming popover on +; the name shows on a glass label when hovering an icon |
| UX-23 | **Permission prompts block the whole window** (window-modal sheet). `window.prompt()` returns nil. | `PermissionPrompt.swift:169` | Popover anchored to the address pill; a text input panel. | Done: popover by the address pill (#231), `window.prompt()` text field (#243) |
| UX-24 | **With the sidebar hidden, nothing shows the site or its security.** | `AddressPill` | Host-and-lock chip for 2 s after navigation. | #227: host-and-lock chip for 2 s |
| UX-25 | **The sidebar items can't be reached with Tab** (Full Keyboard Access): tab rows, tiles, profiles are tap gestures. The split can only be resized with the mouse. | `TabRow`, `FavoritesGrid`, `ProfileSwitcher`, `PageArea.swift:62` | Focusable rows with Return; `split.resize` command. | Done: sidebar (#159, #174); `split.resize` with grip and haptic (#226) |

## P2: polish a design reviewer would flag

| ID | Finding | Where | Fix | Status |
|---|---|---|---|---|
| UX-26 | **No `GlassEffectContainer` anywhere** (DESIGN.md rule 3). Each favorite tile and each bottom-bar control samples glass alone. | `FavoritesGrid.swift:13`, `SidebarView.swift:48` | `glassContainer(spacing:)` helper in `Glass.swift`. | #59 |
| UX-27 | **Downloads is the only floating surface that isn't glass**: a hand-made material, stroke and shadow, radius 12. | `DownloadsPanel.swift:44` | `floatingGlass(in:)` with `CornerRadius.card`. | #59 |
| UX-28 | **The command bar pops in**: `.transition(.opacity)` never runs because the overlay is shown with `isHidden`. | `CommandBarView.swift:21`, `BrowserLayoutView.swift:236` | Fade and 0.98→1 scale, none under Reduce Motion. | #59 |
| UX-29 | **Corner radii are hand-typed** in seven places (5, 6, 8, 10), some not `.continuous`; the page card is 10 on every OS and not concentric with the window. | `TabRow`, `SidebarView`, `AgentStatusBar`, `DownloadsPanel`, `SiteInfoPopover`, `ShortcutsSettings`, `PageArea.swift:9` | Everything through `CornerRadius`, add `small` and `page`. | #59 (sidebar rows); #253 (the rest, `small` and `page`) |
| UX-30 | **The peek sidebar's border keeps its first color** after a Light/Dark switch; corners not continuous; no shadow. | `BrowserLayoutView.swift:60` | Reapply in `viewDidChangeEffectiveAppearance`, as `PageArea` does. | #59 |
| UX-31 | **Fixed font sizes everywhere** (about 40 `.system(size:)`, down to 7 and 9 pt). | many | Text styles; nothing under 10 pt. | #234: text styles, nothing under 10 pt, SwiftLint `tiny_font_size` |
| UX-32 | **Agent status bar and update bar don't match** (flat fill next to glass); the Stop button pauses. | `AgentStatusBar.swift` | Same surface and radius; label "Pause". | #59 |
| UX-33 | **What's New badges**: 9 pt uppercase capsules, "BETTER" instead of "Improved", decorative purple and green. | `WhatsNewCard.swift:29` | | Elsewhere (#46) |
| UX-34 | **Settings details**: Agents' connect buttons overflow at 640 pt; orange warning text has low contrast; Revoke has no confirmation; plain text fields with no edit affordance; three styles of remove button. | `SettingsView.swift`, `SiteRulesSection`, `SharedSignInsSection`, `BrowserIdentitySection` | | #71 (labels, remove buttons, fields, footers); #229 (connect buttons fit, Revoke asks) |
| UX-35 | **Site info popover draws boxes inside glass** (glass-on-glass look); "Clear" should be "Clear Data". | `SiteInfoPopover.swift:177` | Plain stacks with dividers. | #71 |
| UX-36 | **Hand-written plurals and formats**: "1 cookie"/"N cookies", "After N minutes", bytes and percents built by hand; BrowserCore returns English text. | `SiteInfoPopover.swift:166`, `Downloads.swift:51`, `SiteSecurity.swift` | Catalog plurals; `formatted(.byteCount)`. | PR #87 for UI strings (catalog plurals); BrowserCore text still English |
| UX-37 | **Right-to-left**: Settings says Left/Right for leading/trailing; peek edge and split layout are physical. | `SettingsView.swift:174`, `BrowserLayoutView.swift:214`, `PageArea.swift:47` | Resolve against `userInterfaceLayoutDirection`. | Done (#244): sidebar side, peek edge and split order follow the reading direction |
| UX-38 | **Downloads**: no Retry, no time left, can't drag a finished file out, nothing shows a running download once the panel hides. | `DownloadsPanel.swift` | | #228: Retry, time left, drag out, progress ring in the sidebar |
| UX-39 | **Small hit targets**: close buttons are a bare 10 pt glyph; profile buttons 28×26. | `WhatsNewCard`, `DownloadsPanel`, `ProfileSwitcher` | 24 pt frames with a content shape. | #59 (Downloads) |
| UX-40 | **The favorites grid disappears when empty**, so ⌘D and dragging a tab up are never found. | `FavoritesGrid.swift:156` | One dashed "Drag a tab here" tile until the first favorite. | PR (ui-scorecard-errors) |

| UX-41 | **The agent status bar wakes every 2 s even with no agent** (`TimelineView(.periodic)`), a small idle cost. | `AgentStatusBar.swift:10` | Tick only while an agent is active. | Done (#75) |

## Motion

Asked for on 2026-12-16: every interaction that changes what's on screen should move, beautifully
and quickly, never slower than the action itself and never at idle. One file holds the motion:
`BrowserUI/Motion.swift` (`Motion.quick` 0.2 s, `.standard` 0.26 s, `.panel` 0.3 s, springs with
bounce ≤ 0.16; `.row`, `.tile`, `.card(from:)` transitions). With Reduce Motion on, every one of
them becomes a 0.15 s fade and nothing slides or grows.

| Interaction | Before | Now |
|---|---|---|
| Open a tab | row appeared at once | grows from its top edge and fades in, the rest slide down |
| Close a tab | row vanished, the list jumped | fades and shrinks a little, the rest slide up |
| Select a tab | fill jumped | the fill glides to the new tab (matched geometry) |
| Tab starts or stops loading | spinner swapped in | spinner and favicon cross-fade |
| Hover a row or button | instant | 0.2 s fade |
| ⌘T opens and closes | popped (its transition never ran) | rises 6 pt, scales from 0.96 and fades; sinks away on close |
| Move through ⌘T results | highlight jumped | highlight glides between rows; the list resizes smoothly as results change |
| Sidebar shows and hides | 0.18 s linear-ish | 0.22 s with an ease-out curve; none under Reduce Motion |
| Toast | scale 0.9 spring with 0.2 bounce | drops in from the top on `Motion.standard` |
| Restart to Update, agent status | appeared at once | slide up from the bottom of the sidebar |
| Favorites and profiles added, removed, reordered | jumped | tiles grow in and fade out; the active profile's icon morphs (`symbolEffect(.replace)`) |
| Drag to reorder | 0.3 bounce lift | `Motion.quick` lift, `Motion.standard` drop |
| Page loading | nothing with the sidebar hidden | progress line eases forward, fades when done |
| Downloads rows | jumped | grow in; progress bars ease |

Still to do: page card transition when switching tabs and profiles (a short cross-fade of the
web view snapshot), What's New (#46 redesigns it), the split view opening and closing, the peek
sidebar sliding in with a shadow, and error pages fading in. Cost is checked by the app
benchmarks (`app.tab.switch`, `app.commandBar.open`, `app.profile.switch`): springs run in the
render server, nothing animates at rest, and nothing new ticks at idle.

## What a power user from Arc, Dia, Zen or Safari misses first

Kept here so nothing surprises us; most are in [BACKLOG.md](../BACKLOG.md) already.

1. Find on page, print and Save as PDF, a private window (#36).
2. Import from another browser on first run (#55), then the Welcome card (UX-01).
3. A History view (⌘Y) and Recently Closed (UX-11).
4. Folders, archive and renaming tabs in the sidebar.
5. Search shortcuts in ⌘T ("yt cats") and "Ask about this page" for the person, not only agents.

## Done well

- Settings follows System Settings closely: split view, searchable sidebar, grouped forms,
  pane icons on colored squares.
- Glass is gated on both the compiler and the OS, and `CornerRadius` changes per OS.
- Permission questions and the quit prompt are real `NSAlert`s with Safari's wording.
- Drag to reorder ticks the trackpad, respects Reduce Motion and has Move Up/Down for VoiceOver.
- Every action is a command: ⌘1–9, ⌃1–9 and the command bar reach almost everything.

## Screenshots

CI renders the main screens on every macOS build (`-UXScreenshots <folder>`, in
`BrowserUI/UXScreenshots.swift`) and uploads them as the `ux-screenshots` artifact: the first
run, tabs, the command bar empty and with results, the error page, Settings panes, each in Light
and Dark. Look at them when a PR changes the UI, and add a state when you add a screen.
The pictures are drawn from the window's views, so Liquid Glass shows as its fallback material;
check glass on a real Mac. The real screen captures (glass, popovers and panels included) are
also in the job log as small JPEGs between `BEGIN-UXSHOT <name>` and `END-UXSHOT`, base64, for
anyone who can't download artifacts.
