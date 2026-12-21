## Select several tabs

- ⌘-click tabs in the sidebar to pick several; ⇧-click picks every tab from the last one you
  clicked. The tab on screen counts as soon as you start. A plain click ends it.
- Right-click a picked tab: Close N Tabs, Move N Tabs to Folder (or out of folders) and Move N
  Tabs to Profile. ⌘Z brings closed tabs back.
- Moving to another profile opens the pages again there, with that profile's sign-ins, and
  closes them here; ⇧⌘T still reopens them in the first profile. Names you gave tabs go along,
  folders don't. Private tabs can't move to a profile.
- Same from the `koru` CLI and MCP: `tabs.select` with `add` or `range`, then
  `tabs.closeSelected` or `tabs.moveSelected`. Agents can't close or move them: they work on their own tabs.
