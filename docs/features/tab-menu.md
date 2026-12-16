## Tab menu

- Right-click a tab in the sidebar for Copy Link, Duplicate Tab, Rename Tab, Open in Split View, Add to or
  Remove from Favorites, Close Tab, Close Other Tabs and Close Tabs Below, grouped like Safari
  and Arc. Each item runs a command on that tab (`tabs.copyLink`, `tabs.duplicate`,
  `split.open`, `favorites.toggle`, `tabs.close`, `tabs.closeOthers`, `tabs.closeBelow`, all
  with `id`), so ⌘T, shortcuts and the `koru` CLI do the same on the current tab.
- Duplicate Tab opens the same page right below and switches to it.
- Rename Tab… (`tabs.rename`, also in ⌘T) edits the tab's name right in its row: Return or
  clicking away keeps it, Escape cancels, an empty name gives back the page's title. The name
  stays when the page changes, is saved with the tab, and ⌘T and `tabs.list` use it. With
  `title`, the CLI renames without the field; agents only rename tabs they opened.
- Close Other Tabs and Close Tabs Below work on the sidebar's list: favorites keep their tabs.
  Edit › Undo Close Tabs (⌘Z) brings them all back where they were; ⇧⌘T reopens them one at a
  time. Agents can't run them.
- With Full Keyboard Access on, Tab reaches each tab row, shown with a focus ring in the row's
  shape; Return or Space switches to it, Delete closes it. Clicks never focus a row.
