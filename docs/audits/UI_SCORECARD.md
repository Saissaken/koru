# UI scorecard

Every piece of Koru's UI and its main interactions, scored 1 to 10 against the best of Apple's own
apps (Safari, Finder, System Settings on macOS 26). The target is **9 for everything**: premium,
native, nothing a design reviewer would flag beyond nitpicks.

Scored 2026-12-16 from the code of main plus PR #59 (motion, VoiceOver and Dark Mode), by three
reviewers side by side: window and sidebar, floating surfaces and feedback, Settings and menus.
[UX_AUDIT.md](UX_AUDIT.md) (in #59) holds the findings by ID; this file holds the scores and the
plan. Paths are relative to `Packages/BrowserKit/Sources/BrowserUI/`.

**Scale.** 10: indistinguishable from Apple's best. 9: premium and native, only nitpicks. 7: good,
a designer notices issues. 5: works but feels generic or unfinished. 3: broken or missing obvious
states.

**Keep it current.** A PR that moves a score changes its row: new score, and the batch that did it.

## Window and sidebar (about 7 today)

| Piece | Interaction | Score | To get to 9 | Batch |
|---|---|---|---|---|
| Window | Top row, traffic lights | 8 | Fade the buttons with the sidebar instead of hiding them at once (`BrowserWindowController.swift`) | 2 |
| Window | With the sidebar hidden | 5 → 6 | Site chip after navigation (done in #227); a 12 pt drag strip at the page's top edge; traffic lights on hover | 2, 4 |
| Window | Full screen | 6 | Check the top-row inset when the menu bar slides down | 2 |
| Top row | Back, forward, reload | 7 | Pressed state, `CornerRadius`, Reload and Stop swap with a symbol transition | 2 |
| Top row | Stop | 5 | A `page.stop` command (UX-19) | 2 |
| Sidebar | Hide and show | 7 | Animate the page card's corners with the slide, not after it | 2 |
| Sidebar | Peek | 5 | 150 ms dwell, never while dragging; close on leaving the window, Esc or a click; a shadow | 2 |
| Page card | Single card | 7 | Radius concentric with the window (UX-29) | 2 |
| Page card | Switching tabs and profiles | 6 | 0.15 s cross-fade of a snapshot, none under Reduce Motion | 2 |
| Split view | Resize | 6 → 8 | Grip on hover, haptic when panes are even, `split.resize` (done in #226) | 4 |
| Loading bar | Progress | 7 | Run to 100 % then fade; no inset with square corners; follow the focused card in a split | 2 |
| Empty state | No tabs | 8 | Reopen Closed Tab button (finishes UX-02) | 2 |
| Address pill | Click, hover | 7 | Run `tabs.editAddress`; tooltip with ⌘L; VoiceOver hint | 2 |
| Tab row | Hover | 8 | Nothing big | – |
| Tab row | Select | 7 | Scroll the selected tab into view after ⌘1–9, ⌃Tab or ⌘T; run `tabs.select` | 2 |
| Tab row | Close | 6 | Round hover fill, ⌘W in the tooltip, middle-click closes | 2 |
| Tab row | Context menu | 5 | Through commands; Duplicate, Close Others, Split (UX-19) | 3 |
| Tab row | Drag to reorder | 8 | Autoscroll near the edges; `Motion.quick` | 2 |
| Tab row | Keyboard, VoiceOver | 6 | Focusable rows with Return (UX-25) | 3 |
| Favorites | Open, hover | 6 | Show open and loading state on the tile; 8 pt grid; `title — host` tooltip | 2 |
| Favorites | Add, remove | 6 | A `favorites.remove` command | 2 |
| Profiles | Switch | 6 → 7 | Active name shown, naming on + (done in #223); bigger targets (UX-39) | 2, 4 |
| Favicon | Load, Dark Mode | 6 | Fade in; load off the main thread; backing behind black icons in Dark Mode | 2 |
| Sidebar | Spacing and type | 7 | 8 pt grid; text styles (UX-31) | 2 |

## Floating surfaces and feedback (about 6.5 today)

| Piece | Interaction | Score | To get to 9 | Batch |
|---|---|---|---|---|
| ⌘T | Open and close | 8 | Esc clears typed text first, closes on the second press | 2 |
| ⌘T | Typing and results | 5 | Scroll and fit the window; favicons in rows; host and path without `https://`; rank once per keystroke | 2 |
| ⌘T | Keyboard | 7 | Keep the selection in view; ⌘↩ and ⌥↩ (UX-18) | 2 |
| ⌘T | Selected row | 7 | `RowHighlight` instead of its own fill | 2 |
| ⌘T | Ranking | 6 | Subsequence scoring, recent sites when empty (UX-18) | 3 |
| ⌘T | **What a command did** | 3 → 8 | Errors show as a toast instead of a beep; short answers show as a toast | **1** |
| Toast | Appear, dismiss | 8 | Longer for longer text | 2 |
| Toast | Placement | 5 | Don't overlap Downloads | 2 |
| Restart to Update | Show, click | 8 | Hover state before macOS 26 | 2 |
| Agent status | Bar | 7 → 8 | One name, Pause Agents (done in 1); tick only while an agent works (UX-41) | 1, 2 |
| What's New | Card | 5 | Owned by #46: close button name, 24 pt target, `card(from:)` | #46 |
| Downloads | Open, close | 5 | Animate like ⌘T; close is a command; Esc closes | 2 |
| Downloads | Rows, progress | 7 → 8 | Time left, Retry, drag out, sidebar ring (done in #228); Clear looks like a button | 2, 4 |
| Site security button | Hover, click | 7 → 8 | `CornerRadius.row` (done in 1); animated hover | 1, 2 |
| Site info popover | Content | 7 → 9 | Plain sections, no boxes in glass; per-site permissions shown; "Clear Data" | **1** |
| Permission prompt | Ask | 7 → 8 | Esc picks Don't Allow (done in 1); popover instead of a window sheet (#231) | 1, 4 |
| Web notifications | Banners | 8 → 9 | Ask only for what's used (done in 1) | **1** |
| Agent connect | Dialogs | 7 → 9 | Pause Agents wording | **1** |
| Error page | Look | 5 → 8 | Drawn symbols, pill button with hover and focus, Increase Contrast, fade-in | **1** |
| Error page | Actions | 4 | A second action per failure (UX-10) | 3 |

## Settings and menus (about 6.5 today)

| Piece | Interaction | Score | To get to 9 | Batch |
|---|---|---|---|---|
| Settings | Window, sidebar, header | 8 → 9 | Title text style; no full screen | **1** |
| Settings | Search | 7 | Pass the query into Shortcuts | 3 |
| General | Pane | 7 → 9 | Quit prompt in its own section; a summary that covers the pane; commands | **1** |
| Appearance | Pane | 7.5 | Leading and trailing (UX-37); keys from Shortcuts (UX-16) | 3 |
| Shortcuts | Browse and find | 6 → 9 | Search field, sections by area, empty state, plain footer | **1** |
| Shortcuts | Record | 6.5 → 9 | VoiceOver hears that recording started; text styles | **1** |
| Shortcuts | Conflict, reset all | 8 → 9 | Title as a question | **1** |
| Profiles | Rows | 5.5 → 7 | Rounded field, named buttons (done in 1); `profiles.rename`, `setIcon`, `delete` commands | 1, 2 |
| Site rules | Add, remove | 6.5 → 9 | Real picker names, one remove button, commands | **1** |
| Websites | Permissions | 7.5 → 8 | Header case (done in 1); VoiceOver names for rule icons | 1, 2 |
| Features | Toggles | 8.5 → 9 | Through `features.toggle` | **1** |
| Agents | Connect, revoke | 5.5 → 6.5 | Short footer (done in 1); connect buttons that fit; confirm Revoke (UX-34, UX-20) | 1, 2 |
| Shared sign-ins | Pane | 7 → 9 | Rounded field, named remove button | **1** |
| Updates | Pane | 7.5 → 9 | One Version row; plain footer; channel through its command | **1** |
| Settings | VoiceOver | 5 → 9 | Every icon-only button named | **1** |
| Main menu | Structure | 5 → 8 | Search Commands in Help, Bring All to Front, History has Reopen and Clear History…, Copy Link | **1** |
| Main menu | Enabled and checked | 4 → 9 | Items gray out when they can't run; profiles by name with a check; Show or Hide Sidebar | **1** |
| About | Panel | 6 → 9 | "Version 41", not "41 (41)"; copyright | **1** |
| Quit prompt | ⌘Q alert | 8.5 → 9 | ⌘Q again quits | **1** |
| Dock menu | – | 3 → 9 | New Tab and profiles | **1** |
| Brand | In the UI | 9 | – | – |

## Batches

Status 2026-12-16: batch 1 merged in #71, batch 2 in #106, batch 3 in #158 (error page actions,
empty favorites), #159 (tab menu, keyboard focus on tabs) and #160 (fuzzy ⌘T). Rescore from the
`ux-screenshots` artifact and a real Mac before moving scores to 9. Batch 4 (2026-12-17): #222 (UX-11),
#223 (UX-22), #226 (split resize), #227 (UX-24), #228 (UX-38), #229 (UX-20, UX-21, UX-34), #231
(UX-23). Then #234 (UX-31 text styles), #243 (`window.prompt()`), #244 (UX-37 right to left), #245 (blank error page on refused ports). Every UX_AUDIT finding is fixed except small parts of UX-14, UX-16 and UX-29; next is a rescore from the screen captures CI prints in its log.

1. **Settings, menus, command feedback, error page** (this PR). Files #59 doesn't touch, so it can
   merge first.
2. **Sidebar, ⌘T, Downloads, peek, window edges.** Starts when #59 merges: same files.
3. **Larger items already in UX_AUDIT**: UX-10 error actions, UX-18 ranking, UX-19 tab menu, UX-23
   permission popover, UX-25 keyboard access.
