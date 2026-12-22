## Task Manager

- **Task Manager** (Window menu or ⌘T, `tabs.taskManager`) lists every tab of the window's
  profile with the memory and processor its web process uses. Memory is what the process keeps
  in RAM, shared WebKit libraries included, so it reads a little above Activity Monitor's Memory
  column. The heaviest tab comes first; asleep tabs come last. The numbers refresh every
  2 seconds while the window is open, and nothing is read while it is closed.
- Select tabs and press **Sleep** or **Close** in the toolbar, or Delete to close them. Right-click a tab for the
  same choices; double-click it to open it. They run `tabs.sleep` and `tabs.close`, so closing
  can be undone like anywhere else.
- Tabs that share a web process (a page and a pop-up it opened) show the same numbers and say
  "Shared with N".
- The CPU column is the share of one core since the last reading, so 100% is one core fully busy.
  It shows "—" until the second reading.
- Agents and the `koru` CLI get the rows of their own tabs and the tabs you shared with them, as JSON: two readings a second apart, so the CPU share
  is there.
