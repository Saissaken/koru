## Command bar

- ⌘T opens it for a new tab, ⌘L for the current one (prefilled with the address).
- It opens addresses, searches the web, switches to open tabs and runs every command.
- No blank tab is created until you pick something.
- It also finds pages you visited before (history), leaving out the ones already open.
- Ranking: [COMMANDS.md › Command bar](../COMMANDS.md#command-bar-t).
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
