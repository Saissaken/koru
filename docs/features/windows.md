## Windows

- ⌘N (File › New Window, ⌘T **New Window**, the Dock menu, `window.new`) opens another window on
  the next profile that has no window, in the sidebar's order. `window.new profile=<name or id>`
  picks one. Each window has its own sidebar, page, split view and loading bar.
- A window shows one profile, like spaces in Arc. Once every profile has a window, ⌘N opens
  another window on the profile in front, as Safari opens a second window. The two share the
  profile's tabs, but each window has its own selected tab, split and recently used tabs (⌃Tab):
  the new one starts on the tab used most recently that no other window shows, and asks what to
  open when there is none. Switching a window to a profile another window shows (⌃1…⌃9, the
  profile icons, a site rule, an agent's Follow) brings that other window to the front instead.
- A page is on screen in one window at a time. When two windows on one profile select the same
  tab, the window in front shows it and the other says **Shown in Another Window**; a click there
  brings that window to the front with the page.
- The window in front is the one commands act on: the keyboard, the menus, ⌘T, the Dock menu, the
  `koru` CLI and agents' Follow. A click in a window brings it to the front first. The command bar,
  downloads, toasts and other cards show only in the window in front; a window behind shows its
  own page and tabs, live, with the address only in its pill. Its Back and Forward buttons list its
  own tab's pages, and a click on one brings the window to the front first. An update's confetti
  plays in every window open at launch.
- Private browsing turns one window private; ⌘⇧N in another window brings the private one forward.
  Closing the private window discards it, as before. A locked profile is covered in every window
  that shows it.
- Move a tab to another window: drag it from the tab list or the pinned tabs onto that window, or ⌘T **Move Tab to
  Other Window** (`tabs.moveToWindow`, with `window` as a number, 1 for the oldest, when there are
  more than two). The other window comes to the front with the tab selected. When that window shows
  another profile, the page opens again there with its sign-ins, as
  [moving a tab to a profile](move-tab-to-profile.md) does; on the same profile, the tab simply shows
  there and this window goes back to the tab used before. Private tabs stay in the private window.
- Closing a window keeps its profile's tabs, as quitting does; a second window's selection goes with
  it. Koru opens the same windows on the same profiles, where they were, with the tab each one
  showed, at the next launch (Windows.json names each window's profile and its number there;
  Session.json, version 2, keeps a selection for each number, and an older file's becomes the first
  window's).
