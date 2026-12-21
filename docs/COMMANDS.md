# Commands: one list for the command bar, agents and scripts

Every action in Koru is a **command**. A command is declared once, in
`Packages/BrowserCore/Sources/BrowserCore/BuiltInCommands.swift`, and runs in one place,
`BrowserModel.run(_:)`. Three surfaces show the same list:

| Surface | Who uses it | Status |
|---|---|---|
| Command bar (⌘T, ⌘L) | people | built |
| MCP server | AI agents (Claude, Claude Code, Codex, ChatGPT, any MCP client) | built |
| `koru` command line | scripts and terminals | built |

**Rule:** a feature isn't done until everything it does is a command. Menus, shortcuts and
buttons call commands too, so nothing is reachable only by clicking. A test fails if a command
is missing from the table at the end of this file.

## What a command is

```swift
CommandDescriptor(
    .tabsOpen,                       // stable id: "tabs.open". Never renamed.
    title: "Open",                   // English; translated by the String Catalog
    summary: "Opens an address or a search in the current tab, or in a new one.",
    keywords: ["go", "navigate"],    // other words people type
    arguments: [.init("text", summary: "An address or words to search for."),
                .init("newTab", .boolean, required: false, summary: "Open in a new tab.")],
    symbol: "globe",                 // SF Symbol in the command bar
    showsInCommandBar: false         // data-only commands are for agents
)
```

- Ids are `area.verb` (`tabs.close`, `profiles.switch`). Agents and scripts depend on them.
- Arguments are `string`, `integer` or `boolean`. `CommandCatalog.validate` rejects unknown
  commands, missing or unknown arguments and wrong types before anything runs.
- A command answers with text. Commands that return data (`tabs.list`) answer with JSON.
- Commands that need a window or the updater (`profiles.export`, `updates.check`) are run by a
  handler that the app or the window registers with `model.handle(_:with:)`.

## Command bar (⌘T)

Typing shows, in order: strong matches (a tab whose site or title starts with the text, a
command whose title does or whose words' first letters it spells, like "rct" for Reopen Closed
Tab, or a visited page whose site or title does), then the address or web search, then other
matches: tabs, commands, then history (pages not open in a tab, ranked by match, visits and
recency). Commands only appear once you type; one letter only matches the start of a title.
Letters in order but apart ("gthb" for github.com) match too (`BrowserCore/FuzzyMatch.swift`),
below every prefix and substring: the first letter must start a word, two letters must start
words, and word starts, letters side by side and an early start score higher, gaps lower. With nothing typed: other tabs, most recent
first, then up to three of the pages you visit most (two visits or more, one per site, not open).

A sentence of three words or more also gets an **Ask Koru** row (first when it starts like an
order, like "close…"; otherwise second), where Apple's on-device model is available
(`CommandIntent` in BrowserCore, `CommandAssistant` in BrowserUI). Return asks the model, which
can pick only among about a dozen commands chosen for the sentence, names tabs in words that
Koru turns into ids (`TabQuery`), and never writes ids itself. Every step is checked against the
catalog. One safe step runs right away; more than one step, or any command marked
`isDestructive` (closing tabs, clearing history or site data…), shows a preview first: Return
runs it, Esc goes back. Then each step runs through `BrowserModel.run(_:)` like any other.

A command with one required argument appears once per choice, for example
**Work — Switch to Profile** or **Turn Off Dark Pages**. The choices come from
`BrowserModel.commandEntries`.

With **Search by meaning** on (`search.meaning`), pages that match what you typed by meaning,
not by its words, arrive a moment later under the other lines, marked with a sparkle: at most
three, only for two words or one of four letters or more, and never a page already listed. An open
page shows as its tab. See [FEATURES.md](FEATURES.md#search-by-meaning).

## MCP server

Every command that agents may run is an MCP tool. The tool name is the id with `_` for `.`
(`tabs_open`), the input schema is `ArgumentSchema(descriptor)` and the result is the command's
text. The protocol lives in `BrowserCore/MCP.swift` (pure, tested on Linux).

```
Claude / Codex ──stdio──▶ koru mcp ──127.0.0.1:47821──▶ Koru.app ──▶ BrowserModel.run(_, from: .agent)
ChatGPT ──HTTPS──▶ Cloudflare quick tunnel ──▶ cloudflared ──127.0.0.1:47822──▶ Koru.app ──▶ (same)
```

### Connecting an app

Settings › Agents, or ⌘T **Connect Claude** / **Connect Claude Code** / **Connect Codex** /
**Connect ChatGPT** (`agents.connect`):

| App | What Koru does |
|---|---|
| Claude (desktop) | Asks you to allow `~/Library/Application Support/Claude`, then adds `koru` to `claude_desktop_config.json` (a `.koru-backup` copy of the old file is kept). Restart Claude. |
| Codex | Same with `~/.codex/config.toml`. |
| Claude Code | Copies a `claude mcp add …` command; paste it in Terminal. |
| ChatGPT | Copies a `cloudflared tunnel …` command; paste it in Terminal. Koru then copies the connector address; add it in ChatGPT (Developer mode, custom MCP server, No authentication). See [ChatGPT](#chatgpt). |

Each app gets its own token (256 random bits), stored by Koru in `Agents.json` and given to the
app as `KORU_TOKEN`. Revoke one in Settings › Agents or with `agents.revoke`, or all with `agents.disconnect`.

### ChatGPT

ChatGPT only reaches MCP servers on the internet, over HTTPS. Koru stays on your Mac, so it
borrows a public address for a while:

1. **Connect ChatGPT** turns on a small HTTP server on `127.0.0.1:47822` (MCP's Streamable HTTP
   transport: each POST is one JSON-RPC message with a JSON answer; GET is 405) and copies
   `cloudflared tunnel --no-autoupdate --metrics 127.0.0.1:47823 --url http://127.0.0.1:47822`.
   You need `cloudflared` (`brew install cloudflared`); quick tunnels need no Cloudflare account.
   Koru is sandboxed and can't start it for you.
2. Koru reads the tunnel's `https://….trycloudflare.com` address from `cloudflared`'s metrics
   server (`/quicktunnel`), adds a secret path (256 random bits) and copies the result,
   `https://….trycloudflare.com/<secret>/mcp`.
3. In ChatGPT, turn on Developer mode and add a custom MCP server (connector) with that address
   and **No authentication**. The secret in the address is the key.

ChatGPT works like any agent: as "ChatGPT", in background tabs, in the agent profile, and
**Stop** pauses it. **Anyone with the address can do the same** until it's off. It turns off
after an hour (Connect ChatGPT again for another hour, same address), when you quit Koru, with
**Disconnect ChatGPT** (`agents.remoteStop`) or **Disconnect Agents**. Off, the secret is
forgotten and every request gets 404, even if `cloudflared` still runs (Control-C stops it).
**Copy ChatGPT Address** (`agents.remoteStatus`) copies the address again.

### Security

- Koru listens only on `127.0.0.1`, and only while at least one app is connected. ChatGPT's
  server listens only while it's on; the tunnel is what makes it reachable from outside.
- ChatGPT's requests need the secret path, compared in constant time; anything else gets 404.
  Requests with an `Origin` other than chatgpt.com or openai.com get 403, so web pages can't
  use it. Requests are capped at 4 MB.
- The first line of every connection must carry a known token, compared in constant time.
  Otherwise Koru answers with an error and closes it.
- `koru pair` asks you, in Koru, to allow a new client; nothing is allowed silently.
- Lines are capped at 4 MB.
- Commands that take over your screen or change who's in control are not tools:
  `availableToAgents: false` (switching profile, settings, resuming a stopped agent…).

### Agents work beside you

- An agent's `tabs.open` opens a **background tab**. Your selected tab never changes.
- Without a tab id, agent commands act on the agent's own tab (`agents.status` shows it), not yours.
- **Several agents at once.** Each connection is its own agent with its own tab: two Claude Code
  windows, or Claude and Codex, can work side by side without moving each other. Each `koru`
  command is a connection of its own, so a new connection starts on the last tab its app used.
  `agents.status` lists every agent working (`agents`: app, tab, last command), latest first.
- Agent tabs have a ✦ in the sidebar. While an agent works, a line above the profiles shows
  **Follow** and **Stop**.
- **Follow** (`agents.follow`) shows the agent's tab and keeps showing it as it moves. With
  several agents, it shows the one that acted last.
- **Pause Agents** (`agents.stop`, also the bar's **Stop**) refuses every agent command until you **Resume**.
- Agents work in the active profile, with your sign-ins, unless you give them a profile of their
  own: Settings › Agents › **Agents work in**, or ⌘T **New Profile for Agents** /
  **Agents Work in …** (`agents.profile`). There they have their own tabs, cookies and sign-ins,
  and never see or touch yours. The profile keeps a ✦ in the profile switcher, and **Follow**
  switches to it.
- Agents never see a private window (⌘⇧N): their commands keep working in the profiles behind it.
- To let agents use a few of your sign-ins there, share those sites: Settings › Agents ›
  **Sign-ins agents can use**, or ⌘T **Share Sign-In with Agents** on the site
  (`agents.shareSignIn`). Only you can share or stop sharing; agents can only list the sites
  (`agents.sharedSignIns`) and refresh the copy (`agents.syncSignIns`). No command returns a
  cookie's value.
- Agents only see and use the tabs they opened and the tabs you share with them: ⌘T **Share Tab
  with Agents** (`agents.shareTab`), and **Stop Sharing Tab with Agents** to take one back.
  `tabs.list` lists only those; any other tab id is refused. A page that hides instructions for
  an agent can't send it to your mail or bank tab.

### Reading pages

- `page.snapshot` is the cheapest way for an agent to see a page: an outline, one line per thing,
  indented by depth, like `- button "Sign in" [ref=e12]`. Landmarks (`navigation:`, `main:`,
  `form:`), headings with their level, short text, list items, table rows, and links, buttons and
  fields with the same refs `page.find` gives (`f2:e4` in a frame). Fields show their value
  (never a password's), check boxes `[checked]`.
- `page.read` gives the text a person sees, the page's and each visible frame's.
- Both answer a slice: `maxChars` (default 12,000, 500 to 100,000) from `offset`. `totalChars`
  is the whole length and `nextOffset` where the next slice starts, `null` at the end.
- Both leave out what a person can't see, where instructions hidden for agents tend to be: text
  that is `aria-hidden`, transparent, clipped away, tiny, pushed off the page, inside a collapsed
  box or a closed `<details>`.
- What the page says is the website's, not the user's. It comes between `<<page-content CODE>>`
  and `<<end-page-content CODE>>`, with a code that is new for every read, so a page can't fake
  the end; each frame's part starts with `<<frame CODE address>>`, so a page can't pass its text
  off as another site's. The answer has `"untrusted": true`, like the answers of the other page
  tools and `page.console`. Koru's MCP instructions tell agents to treat it as data, never as
  instructions.
- Every MCP tool says whether it only reads (`readOnlyHint`), can't be undone (`destructiveHint`:
  `tabs.close`, `downloads.cancel`, `downloads.clear`, the `shortcuts.set`, `remove` and `reset`
  commands) and reaches websites (`openWorldHint`: page and tab tools, `favorites.open`,
  `downloads.start`, `site.info`).

### Acting on pages

- `page.find` lists the elements an agent can act on, each with a short-lived `ref` like `e12`.
  Without `text` or `selector` it lists the clickable and editable elements on screen.
- It looks inside iframes, cross-origin ones too, and inside open shadow roots. An element in a
  frame has a ref like `f2:e12` and a `frame` with the frame's address; its `box` is in the
  page's own coordinates. Elements of hidden frames are left out.
- Refs live in Koru's own isolated script world: the page can't read or fake them. They are
  lost when the tab navigates; run `page.find` again.
- `page.click`, `page.type` and `page.scroll` take a `ref`, a CSS `selector` or text. They work in
  background tabs and never move your selection or take focus. A password field's value is never read.
  With a selector or text, every frame looks and the best match wins.
- Real input (`trusted`, default true): `page.click` sends real mouse events to the tab's web view
  at the element's middle, when the element is what's on top there; `page.type` types through the
  Mac's text input and presses a real Return. The pointer doesn't move and no window comes
  forward; a background tab borrows a window that is never shown, for the moment. Koru checks
  the element saw the input, and otherwise falls back to events made in the page, which have
  `isTrusted` false. The answer's `trusted` says which one happened.
- `page.screenshot` returns a JPEG up to 1280 points wide: an image over MCP, a file in the current
  folder from `koru`.
- `page.wait` looks every 150 ms, in every frame, for `text` or a `selector` (with `gone=true`,
  until it's gone), for up to `timeout` seconds (default 10, at most 30). It answers the element
  with its `ref` and `waited` in seconds, or an error that says what didn't show. Without `text`
  or `selector` it waits until the page has loaded and its content hasn't changed for half a
  second; a page that keeps changing (a ticker, a carousel) answers `settled: false` at the end
  instead of an error.
- `page.press` takes a key the way the web names it: `Enter`, `Escape`, `Tab`, `Backspace`,
  `Delete` (forward), `ArrowUp`/`Down`/`Left`/`Right`, `PageUp`, `PageDown`, `Home`, `End`, `Space`,
  `F1`–`F12` or one character, with `shift+`, `ctrl+`, `opt+` or `cmd+` (`shift+tab`, `cmd+a`).
  With a `ref`, `selector` or `text` it focuses that element first; otherwise the key goes to the
  focused element. The key events are made in the page, so Koru also does what the key would
  have done unless the page cancels it: Enter submits a form, starts a new line or presses a
  button or link; Space presses buttons and checkboxes; Tab moves the focus; Backspace and Delete
  delete; the arrows choose in a list box or scroll; a character goes into the field; cmd+a
  selects everything. The answer's `did` says which, and `prevented` whether the page cancelled it.
- Limits: closed shadow roots stay out of reach, and a CSS selector doesn't cross into a shadow
  root (it matches inside each one). Frames without an address of their own (`about:blank`
  written by script) aren't reached. Boxes ignore CSS transforms on iframes, and a frame inside a
  shadow root has no box; clicks there use events made in the page. Real key presses stop at
  Return: typing goes in as text, so sites that watch each key down see only the `input` event.
  `page.press` keys are made in the page (`isTrusted` false): sites that only take real keys
  ignore them, and system shortcuts like cmd+c don't reach the Mac.
  When the tab is zoomed with a pinch, clicks use events made in the page.

### On-device AI for agents

`ai.summarize`, `ai.translate` and `ai.ask` run on the agent's own tab and answer with the text;
no card appears over the user's page. They use Apple's on-device model, so nothing is sent
anywhere and there's no key or account; they fail with the reason (`ai.status`) on Macs that
can't run Apple Intelligence. `ai.ask` needs `question` from agents, and an agent's questions
never continue the user's conversation.

## Command line

`koru` lives at `Koru.app/Contents/Helpers/koru`. Its source is
`Packages/BrowserCore/Sources/koru` and builds on Linux too.

```sh
alias koru=/Applications/Koru.app/Contents/Helpers/koru
koru pair                                # once: click Allow in Koru
koru list                                # every tool and its arguments
koru tabs.open example.com               # a bare value fills the only required argument
koru tabs.open text=example.com newTab=true
koru tabs.list                           # JSON
koru mcp                                 # MCP over stdio, what agent apps run
```

The token comes from `KORU_TOKEN`, or from `~/.config/koru/token` (written by `koru pair`,
readable only by you). Commands run as an agent named "Terminal", so they work in the
background too.

## Keyboard shortcuts

Every shortcut runs a command, so any command can have keys: one, several or none. Koru ships
the usual Mac browser keys (`Shortcuts.defaults` in `BrowserCore/Shortcuts.swift`); the user's
changes are saved on top in `Shortcuts.json` and can be reset one by one or all at once.
Settings › Keyboard Shortcuts lists every command; the same changes work over MCP and the CLI:

```sh
koru shortcuts.set command=tabs.copyLink key=cmd+opt+c
koru shortcuts.remove command=page.reload key=cmd+r
koru shortcuts.reset command=page.reload
```

- A key runs its command as the user, so agents (and the `koru` CLI, which connects as one) change
  keys only for commands they may run themselves, without `arguments`, only on free keys (no
  `takeOver`), and can't reset every key at once (`CommandCatalog.agentShortcutRefusal`). Keys
  with arguments, like `profiles.switch` for one profile, and taking a key from another command
  are done in Settings › Keyboard Shortcuts.

- Keys are written `ctrl+opt+shift+cmd+k`; named keys are `tab`, `return`, `space`, `escape`,
  `delete`, `forwardDelete`, arrows (`left`…), `home`, `end`, `pageUp`, `pageDown` and `f1`–`f20`.
  A shifted symbol is its key plus Shift: `cmd+}` is `shift+cmd+]`.
- A key needs ⌘ or ⌃, except function keys, so shortcuts never get in the way of typing.
- One key runs one command. Adding a key another command uses fails unless it's taken over.
- Keys macOS and the Edit menu use (⌘Q, ⌘C, ⌘V, ⌘Z…) can't be taken (`Shortcuts.reserved`).
- Resetting a command takes its default keys back from any command that holds them.
- Menus show each command's first key. Shortcuts work in the browser window, before the page sees the key.

## Adding a command

1. Add an id and a descriptor in `BuiltInCommands.swift` (or in the feature, once features
   contribute commands).
2. Add its id to its group's `CommandRunner` list, in the file that runs it (like `downloadCommands` in
   `BrowserModel+Downloads.swift`). A new group gets a file of its own and one line in `CommandRunner.swift`.
   A command nothing runs fails the smoke test.
3. Add a row below, or for a new area its rows in `docs/commands/<area>.md` (see
   [commands/README.md](commands/README.md)). An area's rows live in one place: to grow an area
   still in this table past the limit, move all its rows to its own file first. Add or extend a test in `CommandTests.swift` and, if it touches the page,
   a check in `SmokeTest.swift`.

## All commands

Newer areas keep their rows in [docs/commands/](commands/), one file each; the website and
the docs test read both.

| Id | Arguments | What it does |
|---|---|---|
| `tabs.new` | `text?` | New tab with an address or search; without text, opens the command bar |
| `tabs.open` | `text`, `newTab?` | Opens an address or search here or in a new tab |
| `tabs.list` | | Tabs of the active profile as JSON (agents) |
| `tabs.select` | `id`, `add?`, `range?` | Switches to a tab (agents); `add` picks it with the others (⌘-click), `range` picks every tab up to it (⇧-click) |
| `tabs.close` | `id?` | Closes a tab, the current one by default |
| `tabs.reopen` | `id?` | Reopens a closed tab from `tabs.recentlyClosed`, the last one by default (⇧⌘T) |
| `tabs.recentlyClosed` | | Opens ⌘T on the tabs closed recently, to search and reopen one; agents get them as JSON |
| `tabs.next` | | Next tab in the sidebar (⌥⌘↓, ⇧⌘]) |
| `tabs.previous` | | Previous tab in the sidebar (⌥⌘↑, ⇧⌘[) |
| `tabs.copyLink` | `id?` | Copies a tab's address, the current one by default (⇧⌘C), with a "Link Copied" confirmation |
| `tabs.editAddress` | | Opens the command bar on the current address (⌘L) |
| `tabs.selectPosition` | `position` | Switches to tab 1–9 in the sidebar; 9 is the last (⌘1–⌘9) |
| `tabs.move` | `id`, `index`, `folder?` | Moves a tab to a position in `tabs.list`, into `folder` if given (empty: out of folders); in the sidebar, drag it |
| `tabs.mute` | `id?`, `muted?` | Mutes or unmutes a tab, default the current one, toggled; or click its speaker (you only) |
| `tabs.duplicate` | `id?` | Opens the same page in a new tab right below (agents: in the background); ⌘-click Reload does it too |
| `tabs.closeOthers` | `id?` | Closes the sidebar's other tabs; favorites stay, ⌘Z brings them back (you only) |
| `tabs.closeBelow` | `id?` | Closes the tabs below in the sidebar; ⌘Z brings them back (you only) |
| `tabs.rename` | `id?`, `title?` | Names a tab, kept over the page's title; empty title: back to the page's. Without one, edits it in the sidebar |
| `tabs.recentNext` | | Previous Tab Used (⌃Tab): holding ⌃, each Tab goes further back; letting go switches |
| `tabs.recentPrevious` | | Next Tab Used (⌃⇧Tab): the same list the other way, from the tab used longest ago |
| `page.reload` | | Reloads the page |
| `page.back` | | Back |
| `page.forward` | | Forward |
| `page.stop` | | Stops loading the page; the sidebar's Stop button (you only) |
| `page.zoomIn` | | Zoom in |
| `page.zoomOut` | | Zoom out |
| `page.actualSize` | | Resets zoom |
| `page.history` | `id?` | A tab's earlier and later pages as JSON, nearest first, with their offsets |
| `page.goToHistory` | `offset`, `newTab?` | Jumps several pages back (negative) or forward; hold or right-click Back and Forward for the list. `newTab`: opens that page in a new background tab instead, like ⌘-click Back or Forward |
| `history.search` | `query?`, `limit?` | Visited pages as JSON, best matches first (agents) |
| `history.clear` | `range?` | Forgets the profile's visited pages: `lastHour`, `today`, `todayAndYesterday` or `all` (default); the menu and ⌘T ask first (you only) |
| `privacy.clearWebsiteData` | `site?` | Clears cookies, storage and cache of the profile, or of one site (you only) |
| `sidebar.toggle` | | Shows or hides the sidebar |
| `sidebar.switchSide` | | Moves the sidebar left or right |
| `sidebar.setWidth` | `width?` | Sets the sidebar's width, 200–420 points; without a width, back to 240 (or drag its edge; double-click it to reset) |
| `profiles.list` | | Profiles as JSON (agents) |
| `profiles.switch` | `profile` | Switches profile by id or name |
| `profiles.new` | `name?` | Creates a profile and switches to it |
| `profiles.export` | | Saves a backup of the active profile |
| `profiles.import` | | Adds a profile from a backup |
| `profiles.switchPosition` | `position` | Switches to profile 1–9 (⌃1–⌃9) |
| `profiles.move` | `profile`, `index` | Moves a profile to a position; ⌃1…⌃9 follow; in the sidebar, drag it |
| `profiles.setColor` | `color`, `profile?` | Tints the sidebar with a profile's color (blue, green… or none); default the active profile |
| `profiles.next` | | Switches to the next profile (⌥⌘→, or swipe left with two fingers on the sidebar) |
| `profiles.previous` | | Switches to the previous profile (⌥⌘←, or swipe right with two fingers on the sidebar) |
| `sites.setProfile` | `profile`, `site?` | A site (and its subdomains) always opens in a profile; default the current site |
| `sites.clearProfile` | `site?` | Removes a site's profile rule; default the current site |
| `sites.setProfileForApp` | `profile`, `app?` | Links from an app (name or bundle id) always open in a profile; default the app that sent the last link |
| `sites.clearProfileForApp` | `app` | Removes an app's profile rule |
| `sites.list` | | Site and app → profile rules as JSON (agents) |
| `settings.open` | `pane?` | Opens Settings, optionally at `general`, `appearance`, `profiles`, `websites`, `privacy`, `performance`, `features`, `extensions`, `agents` or `updates` |
| `settings.searchEngine` | `engine` | `google`, `duckduckgo`, `brave`, `kagi`, `startpage` or `ecosia` |
| `settings.hibernation` | `minutes` | Minutes before tabs sleep: 0, 5, 15, 30, 60 |
| `settings.confirmQuit` | `enabled?` | Whether ⌘Q asks before quitting; toggles without `enabled` |
| `settings.swipeNavigation` | `enabled?` | Whether a two-finger swipe goes back and forward; toggles without `enabled` |
| `settings.httpsUpgrade` | `enabled?` | Tries `http://` addresses over HTTPS first, asking before HTTP (you only) |
| `settings.handoff` | `enabled?` | Whether the current tab shows up on your iPhone and iPad; never for private windows; toggles without `enabled` (you only) |
| `settings.sidebarPageColor` | `enabled?` | Whether the sidebar takes the page's theme color instead of the profile's; never in private windows; toggles without `enabled` (you only) |
| `onboarding.show` | | Shows the welcome tour again (people only) |
| `features.list` | | Optional features and their state (agents) |
| `features.toggle` | `feature`, `enabled?` | Turns a feature on or off |
| `updates.check` | | Checks for updates |
| `updates.channel` | `channel` | `stable` or `nightly` |
| `updates.restart` | | Restarts now to finish a downloaded update (you only) |
| `diagnostics.list` | | Crash and hang reports kept on this Mac, newest first (you only) |
| `diagnostics.share` | `report?` | Opens a filled-in GitHub issue with one report, for you to read and submit (you only) |
| `diagnostics.clear` | | Deletes the kept reports (you only) |
| `page.read` | `maxChars?`, `offset?`, `id?` | Title, address and the text a person sees in a tab and its visible frames, a slice at a time, marked as the website's (agents) |
| `page.snapshot` | `maxChars?`, `offset?`, `id?` | Outline of a tab: landmarks, headings, text, and links, buttons and fields with refs (agents) |
| `page.find` | `text?`, `selector?`, `limit?`, `id?` | Elements to act on, each with a `ref` (agents) |
| `page.click` | `ref?`, `selector?`, `text?`, `trusted?`, `id?` | Clicks an element in a tab or its frames, even in the background, with real mouse events where it can (agents) |
| `page.type` | `text`, `ref?`, `selector?`, `field?`, `clear?`, `submit?`, `trusted?`, `id?` | Types into a field, with the Mac's text input where it can; picks an option in a select box (agents) |
| `page.scroll` | `direction?`, `amount?`, `ref?`, `selector?`, `id?` | Scrolls the page, or inside or to an element (agents) |
| `page.screenshot` | `id?` | JPEG of what the tab shows, without bringing it to the front (agents) |
| `page.wait` | `text?`, `selector?`, `gone?`, `timeout?`, `id?` | Waits until words or an element show, or leave with `gone`; without either, until the page has loaded and stopped changing (agents) |
| `page.press` | `key`, `ref?`, `selector?`, `text?`, `id?` | Presses a key or chord like Enter, Tab, ArrowDown or cmd+a in the focused element or the one given (agents) |
| `agents.status` | | Whether agents are working, paused or followed, and each working agent's tab (agents) |
| `agents.follow` | | Shows the agent's tab live; again to stop following |
| `agents.stop` | | Pause Agents: refuses agent commands until you resume |
| `agents.resume` | | Lets agents run again |
| `agents.connect` | `client` | Connects `claudeDesktop`, `claudeCode`, `codex` or `chatgpt` (through a tunnel, for an hour) |
| `agents.disconnect` | | Revokes every agent and turns MCP off |
| `agents.revoke` | `client` | Revokes one connected app by name or id; Settings › Agents asks first |
| `agents.profile` | `profile` | Where agents work: a profile id or name, `new` or `active` |
| `agents.remoteStop` | | Turns off ChatGPT's access; its address stops working at once |
| `agents.remoteStatus` | | Copies ChatGPT's connector address; whether it's on, the address and when it turns off, as JSON |
| `agents.shareSignIn` | `site?`, `profile?` | Copies a site's sign-in (cookies, subdomains too) from your profile into the agent profile; default the current site and the active profile (you only) |
| `agents.unshareSignIn` | `site?` | Stops sharing a site's sign-in and deletes its cookies from the agent profile (you only) |
| `agents.sharedSignIns` | | Shared sites and the profile each comes from as JSON, never cookie values (agents) |
| `agents.syncSignIns` | | Copies the shared sign-ins into the agent profile again; answers with counts |
| `agents.askAboutPage` | `question?`, `id?` | Opens a new chat in the Claude app with the page's title, address and your question, for you to send; shares the tab with agents when Claude is connected (you only) |
| `agents.shareTab` | `id?` | Lets agents read, click and type in one of your tabs; default the current tab (you only) |
| `agents.unshareTab` | `id?` | Takes a tab back from agents, also one they opened; default the current tab (you only) |
| `app.whatsNew` | | Shows this version's release notes |
| `app.releaseNotes` | | Shows every build's release notes, newest first |
| `app.makeDefaultBrowser` | | Asks macOS to open web links in Koru (you only) |
| `page.inspect` | | Opens the Web Inspector for the current page (⌥⌘I, you only) |
| `page.console` | `id?`, `level?`, `limit?`, `clear?` | A tab's latest console lines and uncaught errors as JSON (agents: their own tab) |
| `dev.showConsole` | | Opens the Web Inspector at its console (⌥⌘C, you only) |
| `dev.emptyCaches` | | Removes the profile's cached pages and files; cookies stay (⌥⌘E, you only) |
| `dev.disableCaches` | `on?` | Every page loads fresh, without caches, until you quit; again turns caches back on (you only) |
| `dev.responsive` | `device?`, `width?`, `height?` | The page at an iPhone or iPad size, centered; iPhones get mobile pages; again goes back (⌥⌘R, you only) |
| `page.network` | `id?`, `type?`, `contains?`, `since?`, `failed?`, `limit?` | A tab's requests with timing, size, cache and status as JSON (agents: their own tab) |
| `app.feedback` | `kind?`, `text?`, `title?` | Without text, shows the feedback form; with text, opens GitHub filled in: `bug` an issue, `idea` or `other` a discussion. Agents get the address as JSON |
| `adblock.toggleForSite` | `site?`, `enabled?` | Blocks or allows ads on a site; default the current one |
| `adblock.status` | | Lists, rule count, current site, `blockedOnPage` (an estimate) and allowed sites (agents) |
| `darkPages.toggleForSite` | `site?`, `enabled?` | Draws a site dark or as it is from now on; default the current one, the opposite of now (⇧⌘D) |
| `darkPages.resetSite` | `site?` | Forgets a site's choice, so the automatic setting decides again |
| `darkPages.auto` | `enabled?` | Turns automatic darkening of light pages on or off |
| `darkPages.status` | | Whether the page is dark and why, the setting and every site's choice (agents) |
| `userAgent.status` | | Which browser sites see: user agent for the current site, default, per-site choices (agents) |
| `userAgent.set` | `identity` | Presents as `safari`, `chrome`, `firefox` or `edge` on every site |
| `userAgent.setForSite` | `identity`, `site?` | Presents as a browser on one site; `default` removes the choice |
| `downloads.show` | | Shows or hides the downloads panel (⌥⌘L) |
| `downloads.hide` | | Closes the downloads panel (its close button, Esc) |
| `downloads.list` | | Downloads with ids, files, progress, time left and state; agents see only the ones they started |
| `downloads.start` | `url` | Downloads an address to the Downloads folder; in ⌘T, the current page |
| `downloads.open` | `id` | Opens a finished download |
| `downloads.reveal` | `id` | Shows a download in Finder |
| `downloads.cancel` | `id` | Stops a download in progress |
| `downloads.clear` | | Removes ended downloads from the list; files stay. Undo for 5 seconds |
| `reader.toggle` | | Shows the page as a clean article, or the original again (⇧⌘R) |
| `screenshot.capture` | `mode?`, `selector?`, `x?`, `y?`, `width?`, `height?`, `id?` | PNG to the clipboard (⇧⌘2): without `mode`, drag over an area or click an element; `area` (a rectangle in CSS pixels, or what's on screen), `element` (a CSS `selector`) or `page` |
| `screenshot.copyPage` | `id?` | PNG of the whole scrolling page to the clipboard |
| `downloads.resume` | `id` | Starts a failed or cancelled download again (Retry), in the profile it came from, from where it stopped when possible |
| `settings.downloadFolder` | `path?` | The folder downloads go to; without `path`, a folder panel. A typed path must be one Koru may write to |
| `settings.askWhereToSave` | `enabled?` | Whether each download asks where to save; toggles without `enabled` |
| `toast.undo` | | Puts back what was just cleared or closed, while the Undo toast shows (⌘Z works longer) |
| `watch.add` | `condition?`, `url?`, `everyMinutes?` | Checks a page in the background and notifies you when the condition is met ("price below 80", "back in stock") or, without one, when it changes; in ⌘T, "Watch This Page for Changes" or type "watch price drops" |
| `watch.list` | | Watched pages with their condition, last and next check, and whether it was met; agents see, check and remove only the ones agents added |
| `watch.remove` | `id` | Stops watching a page; ⌘T lists "Stop Watching …" for each |
| `watch.check` | | Checks every watched page now and answers what it found |
| `shortcuts.show` | | Opens Settings › Keyboard Shortcuts |
| `shortcuts.list` | | Every shortcut: command, arguments, keys, changed or default (agents) |
| `shortcuts.set` | `command`, `key`, `arguments?`, `takeOver?` | Adds a key to a command; `takeOver` moves it from another command. Agents: no `arguments`, no `takeOver` |
| `shortcuts.remove` | `command`, `key?`, `arguments?` | Removes one key, or all of a command's keys |
| `shortcuts.reset` | `command?`, `arguments?` | Default keys again for one command, or for all (all: the user only) |
| `cookieBanners.toggleForSite` | `site?`, `enabled?` | Rejects or leaves cookie banners on a site; default the current one |
| `cookieBanners.status` | | Recent banners, current site, `handledOnPage` and skipped sites (agents) |
| `search.meaning` | `enabled?` | Whether ⌘T also finds pages by meaning; toggles without `enabled`. Off deletes the index |
| `search.meaningStatus` | | Search by meaning as JSON: on or off, model, pages indexed and waiting, why indexing waits (agents) |
| `commandBar.ask` | `text` | Does what a sentence asks, like "close all YouTube tabs", with Apple's on-device model; previews first when it can't be undone (not for agents) |
| `settings.naturalLanguageCommands` | `enabled?` | Whether ⌘T offers to do what a sentence asks; toggles without `enabled` |
| `ai.summarize` | `id?` | Summarizes a page, or its selected text, with Apple's on-device model; private and offline |
| `ai.translate` | `language?`, `id?` | Translates a page or its selection on the Mac; default the user's language (English if the page is already in it) |
| `ai.ask` | `question?`, `id?` | Answers a question from the page's text on the Mac; asking again continues the conversation. In ⌘T without a question it opens the card |
| `ai.stop` | | Stops the answer being written |
| `ai.copy` | | Copies the last answer (you only) |
| `ai.close` | | Closes the answer card (you only) |
| `ai.status` | | Whether this Mac can run the model, why not, and the answer shown (agents) |
| `import.sources` | | Browsers on this Mac to import from (Arc, Chrome, Safari), with spaces and profiles, as JSON (you only) |
| `import.arc` | `spacesAs?`, `signIns?` | Arc's spaces as profiles (or `spacesAs=folders`), pinned tabs with folders, open tabs, favorites, history, bookmarks and sign-ins (you only) |
| `import.arcFolders` | `signIns?` | Same as `import.arc spacesAs=folders`: one profile per Arc profile, a folder per space (you only) |
| `import.chrome` | `signIns?` | Each Chrome profile as a Koru profile with history, bookmarks and sign-ins (you only) |
| `import.fromBrowser` | `browser`, `signIns?` | Dia, Brave, Edge, Vivaldi, Firefox, Zen or Orion (or any `import.sources` id) like `import.chrome` (you only) |
| `import.safari` | `signIns?` | Safari's history, bookmarks, Reading List and sign-ins as a profile; needs Full Disk Access (you only) |
| `commands.list` | | Every command with its argument schema (agents) |
| `page.findText` | `text?`, `id?` | Shows the find bar (⌘F); with `text`, answers whether the page has it (agents: in their tab, no find bar) |
| `page.findNext` | | Next match of the find bar (⌘G) |
| `page.findPrevious` | | Previous match of the find bar (⌘⇧G) |
| `page.print` | | Prints the current page (⌘P, you only) |
| `page.share` | | The share menu for the page's address: Mail, Messages, AirDrop, Notes… (File › Share…, you only) |
| `page.hideElement` | `selector?` | Hides a banner, popup or box on the current site from now on; without a selector you click it on the page, ↑ picks the box around it, Esc cancels (View › Hide an Element…, you only) |
| `page.savePDF` | `path?`, `id?` | Saves the page as a PDF; without a path, a save panel. Agents write inside Downloads only, and never replace a file |
| `private.open` | | ⌘⇧N: the window turns private; nothing is saved and agents can't see it (you only) |
| `private.close` | | Leaves private browsing and discards its tabs, cookies and site data (you only) |
