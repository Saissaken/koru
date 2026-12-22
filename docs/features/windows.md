## Windows

- ⌘N (File › New Window, ⌘T **New Window**, the Dock menu, `window.new`) opens another window on
  the next profile that has no window, in the sidebar's order. `window.new profile=<name or id>`
  picks one. Each window has its own sidebar, page, split view and loading bar.
- A window shows one profile, and a profile shows in one window at a time, like spaces in Arc.
  Each profile keeps one selected tab and one split, so two windows never fight over a page.
  Switching a window to a profile another window shows (⌃1…⌃9, the profile icons, a site rule, an
  agent's Follow) brings that other window to the front instead. With every profile in a window,
  ⌘N says so: add a profile for another window.
- The window in front is the one commands act on: the keyboard, the menus, ⌘T, the Dock menu, the
  `koru` CLI and agents' Follow. A click in a window brings it to the front first. The command bar,
  downloads, toasts and other cards show only in the window in front; a window behind shows its
  own page and tabs, live, with the address only in its pill.
- Private browsing turns one window private; ⌘⇧N in another window brings the private one forward.
  Closing the private window discards it, as before. A locked profile is covered in every window
  that shows it.
- Move a tab to another window: drag it from the tab list onto that window, or ⌘T **Move Tab to
  Other Window** (`tabs.moveToWindow`, with `window` as a number, 1 for the oldest, when there are
  more than two). The other window comes to the front with the tab selected. Since that window shows
  another profile, the page opens again there with its sign-ins, as
  [moving a tab to a profile](move-tab-to-profile.md) does. Private tabs stay in the private window.
- Closing a window keeps its profile's tabs, as quitting does. Koru opens the same windows on the
  same profiles, where they were, at the next launch (Windows.json, with `schemaVersion`;
  Session.json doesn't change, since tabs stay per profile).
- Why one profile per window: the selected tab, the split and the recently used tabs are the
  profile's (Session.json), and a page can show in one window only. Two windows on one profile need
  each window to keep its own selection first ([AR-08](../ARCHITECTURE_REVIEW.md)).
