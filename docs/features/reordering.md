## Reordering

- Drag any tab or favorite anywhere in the sidebar: to the favorites, among the pinned tabs, into
  a folder or among the tabs below the line, from any of them to any other (`tabs.place`).
- The sidebar shows the drop before you let go. The tab follows the pointer as a card, a row over
  the lists and a tile over the favorites, and an empty slot opens in the exact place it will
  take. The rest slides out of the way once, and nothing moves while the pointer is still.
- Under a folder's last tab there are two places: in the folder, and a little lower, out of it.
  A collapsed folder lights up and takes the tab inside.
- Hold the tab near the top or bottom of a long list and the list scrolls. Esc, or letting go away
  from the sidebar, puts the tab back where it was.
- What can't take the tab is skipped: a site that's already a favorite, or a new tab without a
  page, goes to the nearest place that can. The favorites take up to 12.
- A tab also drops on the page's edge ([split view](split-view.md)), another profile's icon or
  another window.
- The trackpad taps lightly at each new place, and firmer when the tab crosses into another group.
- Drag profiles to reorder them too. ⌃1…⌃9 follow their order.
- The same from agents and the command line: `tabs.move`, `favorites.move`, `profiles.move`. For
  VoiceOver, every row and tile has Move Up and Move Down.
- The rules are in BrowserCore: `SidebarPlace` moves the tab, `SidebarSlots` lists the places and
  `SidebarDragMap` turns the pointer into one. Places are worked out from the rows' heights, never
  measured, so rows sliding can't move them. `-SmokeOnly sidebarDrag` drags in the real window.
