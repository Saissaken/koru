---
title: "Every action in Koru is a command: here is why"
description: "Koru, an open source Mac browser, runs its command bar, menus, shortcuts, MCP server and command line from one list of commands. What that gives and what it costs."
date: 2026-12-24
author: The Koru team
tags: [engineering, commands, mcp, command-line, keyboard, mac]
draft: false
faq:
  - q: "Is there a browser for Mac with a command palette for every action?"
    a: "Koru is built around that idea. Its actions are declared as commands, and ⌘T opens a command bar that searches commands, tabs and history. The bar does not list every command: some only return data, and they are meant for agents and scripts."
  - q: "What browser for macOS can be scripted from the command line?"
    a: "Koru ships a `koru` command line inside the app. Pair it once, then run commands such as `koru tabs.open example.com` or `koru tabs.list`. It connects as an agent named Terminal, so it cannot run user-only commands."
  - q: "Is there a Mac browser with an MCP server so Claude Code can open and read tabs?"
    a: "Yes. Koru has an MCP server. In Settings › Agents, connect Claude Code: Koru copies a command that you paste in Terminal. After that it can open and read tabs. It sees only the tabs it opened and the tabs you share with it."
  - q: "Can an agent do everything I can do in Koru?"
    a: "No. Some commands are for the user only, such as switching profile or resuming paused agents. You can also pause agents at any time."
---

Koru is an open source browser for Mac where every action is a command, declared once in one list. The command bar (⌘T), menus, keyboard shortcuts, the MCP server for AI agents and the `koru` command line all run commands from that list through the same function. So you can type an action, give it a key or script it, within rules that depend on who is asking.

## What is a command?

A command has a stable id, an English title, a one-sentence summary, search keywords, typed arguments and a few flags. This is the declaration of `tabs.open`:

```swift
.init(.tabsOpen, title: "Open", summary: "Opens an address or a search in the current tab, or in a new one.",
      keywords: ["go", "navigate", "url"],
      arguments: [.init("text", summary: "An address or words to search for."),
                  .init("newTab", .boolean, required: false, summary: "Open in a new tab. Default false.")],
      symbol: "globe", showsInCommandBar: false),
```

The id never changes, because agents and scripts depend on it. `showsInCommandBar: false` keeps this one out of ⌘T, where typing an address already opens it. Another flag, `availableToAgents`, decides whether agents get it at all.

The reasoning is simple. If each menu item and each agent tool had its own code, they could drift apart. With one list, a feature isn't done until what it does is a command, and nothing should be reachable only by clicking.

## One path, whoever asks

Every command goes through `BrowserModel.run(_:)`:

1. The call is checked against the catalog. An unknown command, a missing or unknown argument, or a wrong type is refused before anything runs.
2. Rules about the caller and the window apply, such as a locked profile, a private window or paused agents.
3. The command goes to the code that owns it: a feature, a window or app handler, or a built-in runner.

## What each surface gets

| Surface | What it gets from the list |
| --- | --- |
| Command bar (⌘T) | Titles, keywords and symbols to search, and one line per choice, such as each profile you can switch to |
| Menus | The same commands, each showing its first shortcut if it has one. Standard Mac items such as Copy, Hide and Quit stay with macOS and are not commands |
| Keyboard shortcuts | Any command can have one key, several, or none |
| MCP server | One tool per command that agents may run, with its input schema |
| `koru` command line | The same commands as agents get; `koru list` prints them with their arguments |

In [MCP](https://modelcontextprotocol.io/specification/2025-06-18/server/tools), a tool has a name, a description and an input schema, which is close to what a command already is. Koru's tool name is the id with `_` for `.`, so `tabs.open` becomes `tabs_open`.

From Terminal it looks like this:

```sh
alias koru=/Applications/Koru.app/Contents/Helpers/koru
koru pair                                # once: click Allow in Koru
koru tabs.open example.com
koru tabs.list                           # JSON
koru shortcuts.set command=tabs.copyLink key=cmd+opt+c
```

For what to try in ⌘T, see [ten things to type into ⌘T](/koru/journal/things-to-type-into-command-bar/).

## The same list, different rules

One list does not mean every caller has the same rights.

- **Agents see their own tabs.** They see and use only the tabs they opened, the pages those open, and the tabs you hand them with Share Tab with Agents (`agents.shareTab`). Their `tabs.open` opens a background tab, so your selected tab stays put.
- **Some commands are yours alone.** Switching profile (`profiles.switch`) and resuming agents (`agents.resume`) are not offered to agents.
- **The rules look at arguments too.** An agent can give a shortcut only to a command it may run itself, with no arguments, and on a free key.
- **You can pause.** Pause Agents (`agents.stop`) refuses every agent command until you resume.
- **The command line counts as an agent.** `koru` connects as an agent named "Terminal". It works in the background and follows the agent rules, including pause.

## What keeps the list honest

- **Validation.** The same check runs for a menu command, an MCP call and a script.
- **A docs test.** It fails if a command has no row in the [command docs](https://github.com/Saissaken/koru/tree/main/docs/commands).
- **A smoke test.** In the running app, it fails if a command has no runner, feature or handler behind it.
- **An agent scope test.** Commands are open to agents unless marked otherwise. So each open one needs a line in `security/agent-commands.txt` saying what it reaches and why that is safe.

## What it costs

A new action is more than a button. It needs an id and a declaration, code that runs it, a docs row, a test and, if agents may run it, a scope line. The id is then hard to take back, because someone's script may use it.

The checks have limits. The docs test checks that a row exists, not that it is right. The tests that read the catalog also rely on a hand-kept list of each feature's commands, so a new list has to be added there.

The default is also something to watch. A new command is offered to agents unless its author says no. The scope test forces that decision into a file, but a person still has to make it well.

And a shared list does not make a command easy to find. ⌘T shows commands only once you type, and you may not guess the word for what you want.

## Where Koru stands

| Works today | Limits |
| --- | --- |
| One list for ⌘T, menus, shortcuts, MCP and `koru` | Not every command appears on every surface |
| Keys for any command, changed in Settings › Keyboard Shortcuts | A key needs ⌘ or ⌃, except function keys, and some Mac keys are reserved |
| MCP for Claude, Claude Code, Codex, ChatGPT and other MCP clients | ChatGPT needs a Cloudflare tunnel that you start, and Cloudflare can see the traffic |
| `koru` from Terminal and scripts | Needs Koru, a one-time pairing, and cannot run user-only commands |

## Sources

- Koru docs: [commands](https://github.com/Saissaken/koru/blob/main/docs/COMMANDS.md), [agents and MCP](https://github.com/Saissaken/koru/blob/main/docs/features/agents-mcp.md), and [keyboard shortcuts](https://github.com/Saissaken/koru/blob/main/docs/features/keyboard-shortcuts.md)
- Koru code: [`BrowserModel+Commands.swift`](https://github.com/Saissaken/koru/blob/main/Packages/BrowserKit/Sources/BrowserUI/BrowserModel%2BCommands.swift)
- Model Context Protocol: [Tools](https://modelcontextprotocol.io/specification/2025-06-18/server/tools)

Next: press ⌘T, type "tab", and read what comes up.
