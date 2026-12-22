# Commands: one list for the command bar, agents and scripts

Every action in Koru is a **command**. A command is declared once, in its area's file in
`Packages/BrowserCore/Sources/BrowserCore/` (like `TabCommands.swift`), or by its feature, through
`BrowserFeature.commands`, and runs in one place, `BrowserModel.run(_:)`. Three surfaces show the same list:

| Surface | Who uses it | Status |
|---|---|---|
| Command bar (⌘T, ⌘L) | people | built |
| MCP server | AI agents (Claude, Claude Code, Codex, ChatGPT, any MCP client) | built |
| `koru` command line | scripts and terminals | built |

**Rule:** a feature isn't done until everything it does is a command. Menus, shortcuts and
buttons call commands too, so nothing is reachable only by clicking. A test fails if a command
has no row in the [command rows](commands/), one file per area.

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
  handler that the app or the window registers with `model.handle(_:with:)`. A window command agents
  run too (`page.findText`, `page.savePDF`, `app.feedback`) registers with `model.handle(_:inContext:)`
  and takes its session and tab from the `CommandContext`, like every model runner.

## Command bar (⌘T)

Typing shows, in order: strong matches (a tab whose site or title starts with the text, a
command whose title does or whose words' first letters it spells, like "rct" for Reopen Closed
Tab, or a visited page whose site or title does), then the address or web search, then other
matches: tabs, commands, then history (pages not open in a tab, ranked by match, visits and
recency). Commands only appear once you type; one letter only matches the start of a title. A word of a command's own title beats a word of its choice, like the site in Allow Camera on example.com.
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
page shows as its tab. See [Search by meaning](features/search-by-meaning.md).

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
- An agent's requests run side by side (up to 16 at once), so a slow page tool doesn't hold up the
  next one. MCP's `notifications/cancelled` stops a request, which then gets no answer.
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
  `isTrusted` false. The answer's `trusted` says which one happened; `confirmed` false means the
  input was sent but the page was too busy to say it saw it, so Koru doesn't send it twice.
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

1. Add an id and a descriptor in its area's `<Area>Commands.swift` (a new area: a new file, its list
   added at the end of `CommandCatalog.builtIn`), or for a feature in its own list that the
   feature returns from `commands`, in a Foundation-only file the core tests can read (like
   `DarkPagesCommands.swift` or `AdBlockRules/AdBlockCommands.swift`; add it to the tests' `everyCommand`).
2. Add its id to its group's `CommandRunner` list, in the file that runs it (like `downloadCommands` in
   `BrowserModel+Downloads.swift`). A new group gets a file of its own and one line in `CommandRunner.swift`.
   A command nothing runs fails the smoke test.
3. Add its row to its area's file in `docs/commands/`, or a new file for a new area (see
   [commands/README.md](commands/README.md)). Add or extend a test in `CommandTests.swift` and,
   if it touches the page, a check in its area's `SmokeTest+<Area>.swift`.

## All commands

Every command has one row in [docs/commands/](commands/), in the file of its area: `tabs.md`
for the core tab commands, `pinned-tabs.md` for pinned tabs, and so on. The website and the
docs test read them all.
