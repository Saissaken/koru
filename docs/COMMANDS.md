# Commands: one list for the command bar, agents and scripts

Every action in Koru is a **command**. A command is declared once, in
`Packages/BrowserCore/Sources/BrowserCore/BuiltInCommands.swift`, and runs in one place,
`BrowserModel.run(_:)`. Three surfaces show the same list:

| Surface | Who uses it | Status |
|---|---|---|
| Command bar (⌘T, ⌘L) | people | built |
| MCP server | AI agents (Claude, Codex, ChatGPT, any MCP client) | next |
| `koru` command line | scripts and terminals | next |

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

Typing shows, in order: strong matches (a tab whose site or title starts with the text, or a
command whose title does), then the address or web search, then other matches. Commands only
appear once you type; one letter only matches the start of a title.

A command with one required argument appears once per choice, for example
**Work — Switch to Profile** or **Turn Off Dark Pages**. The choices come from
`BrowserModel.commandEntries`.

## MCP server (next)

Design, so agents get exactly what the command bar has:

1. Each command becomes an MCP tool. Tool name: the id with `_` for `.` (`tabs_open`).
   The input schema is `ArgumentSchema(descriptor)`; the result is the command's text.
2. Koru listens on `127.0.0.1` only. Nothing is reachable from the network.
3. A client must pair once: Koru shows "Allow *client* to control Koru?" and, if allowed,
   gives it a token. Revoking is one click in Settings.
4. MCP clients start processes over stdio, so the `koru` command line (shipped inside the app)
   doubles as the bridge: `koru mcp` speaks MCP on stdio and forwards to the running app.
5. Commands run in the active profile. A dedicated agent profile comes later, so agents use
   your sign-ins without touching your tabs.

**Connect to Claude or Codex** will be a button in Settings and a command (`agents.connect`):
it writes the client's MCP config after you confirm the file in a standard Open dialog.

## Command line (next)

`koru` lives at `Koru.app/Contents/Helpers/koru`. It talks to the running app over the same
channel as MCP.

```sh
koru list                                # every command and its arguments
koru tabs.open text=example.com newTab=true
koru tabs.list                           # JSON
koru mcp                                 # MCP over stdio, for agent clients
```

## Adding a command

1. Add an id and a descriptor in `BuiltInCommands.swift` (or in the feature, once features
   contribute commands).
2. Handle it in `BrowserModel+Commands.swift`, or register a handler where the UI lives.
3. Add a row below. Add or extend a test in `CommandTests.swift` and, if it touches the page,
   a check in `SmokeTest.swift`.

## All commands

| Id | Arguments | What it does |
|---|---|---|
| `tabs.new` | `text?` | New tab with an address or search; without text, opens the command bar |
| `tabs.open` | `text`, `newTab?` | Opens an address or search here or in a new tab |
| `tabs.list` | | Tabs of the active profile as JSON (agents) |
| `tabs.select` | `id` | Switches to a tab (agents) |
| `tabs.close` | `id?` | Closes a tab, the current one by default |
| `tabs.reopen` | | Reopens the last closed tab |
| `tabs.next` | | Next tab |
| `tabs.previous` | | Previous tab |
| `tabs.copyLink` | | Copies the current address |
| `page.reload` | | Reloads the page |
| `page.back` | | Back |
| `page.forward` | | Forward |
| `page.zoomIn` | | Zoom in |
| `page.zoomOut` | | Zoom out |
| `page.actualSize` | | Resets zoom |
| `favorites.toggle` | | Adds or removes the current site |
| `favorites.list` | | Favorites as JSON (agents) |
| `favorites.open` | `id` | Opens a favorite |
| `sidebar.toggle` | | Shows or hides the sidebar |
| `sidebar.switchSide` | | Moves the sidebar left or right |
| `profiles.list` | | Profiles as JSON (agents) |
| `profiles.switch` | `profile` | Switches profile by id or name |
| `profiles.new` | `name?` | Creates a profile and switches to it |
| `profiles.export` | | Saves a backup of the active profile |
| `profiles.import` | | Adds a profile from a backup |
| `settings.open` | | Opens Settings |
| `settings.searchEngine` | `engine` | `google` or `duckduckgo` |
| `settings.hibernation` | `minutes` | Minutes before tabs sleep: 0, 5, 15, 30, 60 |
| `features.list` | | Optional features and their state (agents) |
| `features.toggle` | `feature`, `enabled?` | Turns a feature on or off |
| `updates.check` | | Checks for updates |
| `updates.channel` | `channel` | `stable` or `nightly` |
| `page.read` | `id?` | Title, address and visible text of a tab (agents) |
| `agents.status` | | Whether an agent is working, paused or followed (agents) |
| `agents.follow` | | Shows the agent's tab live; again to stop following |
| `agents.stop` | | Pauses agents until you resume |
| `agents.resume` | | Lets agents run again |
| `agents.connect` | `client` | Connects `claudeDesktop`, `claudeCode` or `codex` |
| `agents.disconnect` | | Revokes every agent and turns MCP off |
| `commands.list` | | Every command with its argument schema (agents) |
