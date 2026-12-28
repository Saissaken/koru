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
- Shortcuts work on any keyboard layout. Where a key needs ⌥ or ⇧ (on Spanish, German or French,
  ⌘[ is pressed as ⌥⌘ plus the key that types "["), Koru reads the character you typed. On French,
  ⌘1–⌘9 and ⌃1–⌃9 use the number row keys as they are (⌘&, ⌘é…). A key bound as pressed wins.
- Menus show each command's first key, and ⌘T shows it beside each command.
- Agents and scripts: `shortcuts.list`, `shortcuts.set`, `shortcuts.remove`, `shortcuts.reset`.
  A key runs its command as you, so agents can only change keys of commands they may run themselves,
  without arguments, never take a key another command uses and never reset them all
  ([COMMANDS.md](../COMMANDS.md#keyboard-shortcuts)). Saved in `Shortcuts.json`, only what changed.
