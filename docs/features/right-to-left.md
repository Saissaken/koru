## Right-to-left languages

- With macOS set to a right-to-left language such as Arabic or Hebrew, the window mirrors like
  Finder's and Mail's: the sidebar starts on the right. Its setting is stored as leading or
  trailing (`SidebarPosition`), and `SidebarPosition.side(in:)` in BrowserCore turns it into a
  side of the screen for that reading direction.
- Settings › Appearance and the onboarding still say Left and Right, the side the sidebar is on
  for you: the segments mirror, so in Arabic the first one says Right.
- The edge you push the pointer against to peek, the edge you drag to resize, the window buttons
  and the permission popover's arrow follow the sidebar's side.
- A split view's cards go in reading order: the first tab is on the right in a right-to-left
  language. Dragging a gap and dropping a tab on the page's edge follow that order, and ⌃⌥⌘← and
  ⌃⌥⌘→ move a divider the way the arrow points. `split.add`'s `position` and `split.resize`'s
  `by` count from the start of the line.
