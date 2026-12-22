| Id | Arguments | What it does |
|---|---|---|
| `shortcuts.show` | | Opens Settings › Keyboard Shortcuts |
| `shortcuts.list` | | Every shortcut: command, arguments, keys, changed or default (agents) |
| `shortcuts.set` | `command`, `key`, `arguments?`, `takeOver?` | Adds a key to a command; `takeOver` moves it from another command. Agents: no `arguments`, no `takeOver` |
| `shortcuts.remove` | `command`, `key?`, `arguments?` | Removes one key, or all of a command's keys |
| `shortcuts.reset` | `command?`, `arguments?` | Default keys again for one command, or for all (all: the user only) |
