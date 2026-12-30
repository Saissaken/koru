| Id | Arguments | What it does |
|---|---|---|
| `tabs.new` | `text?` | New tab with an address or search; without text, opens the command bar |
| `tabs.open` | `text`, `newTab?` | Opens an address or search here or in a new tab |
| `tabs.list` | | Tabs of the active profile as JSON (agents) |
| `tabs.select` | `id`, `add?`, `range?` | Switches to a tab (agents); `add` picks it with the others (⌘-click), `range` picks every tab up to it (⇧-click) |
| `tabs.close` | `id?` | Closes a tab, the current one by default |
| `tabs.reopen` | `id?` | Reopens a closed tab from `tabs.recentlyClosed`, the last one by default (⇧⌘T) |
| `tabs.recentlyClosed` | | Opens ⌘T on the tabs closed recently, to search and reopen one; agents get them as JSON |
| `tabs.next` | | Next tab in the sidebar (⌥⌘↓, ⇧⌘]) |
| `tabs.previous` | | Previous tab in the sidebar (⌥⌘↑, ⇧⌘[) |
| `tabs.copyLink` | `id?` | Copies a tab's address, the current one by default (⇧⌘C), with a "Link Copied" confirmation |
| `tabs.editAddress` | | Opens the command bar on the current address (⌘L) |
| `tabs.selectPosition` | `position` | Switches to tab 1–9 in the sidebar; 9 is the last (⌘1–⌘9) |
| `tabs.move` | `id`, `index`, `folder?` | Moves a tab to a position in `tabs.list`, into `folder` if given (empty: out of folders); in the sidebar, drag it |
| `tabs.place` | `id`, `section`, `before?`, `beforeFolder?`, `folder?` | Moves a tab or a favorite to an exact place: `section` is `favorites`, `pinned` or `tabs`, before another tab, favorite or folder (default: last), in `folder` if given; in the sidebar, drag it (you only) |
| `tabs.mute` | `id?`, `muted?` | Mutes or unmutes a tab, default the current one, toggled; or click its speaker (you only) |
| `tabs.duplicate` | `id?` | Opens the same page in a new tab right below (agents: in the background); ⌘-click Reload does it too |
| `tabs.closeOthers` | `id?` | Closes the sidebar's other tabs; favorites stay, ⌘Z brings them back (you only) |
| `tabs.closeBelow` | `id?` | Closes the tabs below in the sidebar; ⌘Z brings them back (you only) |
| `tabs.rename` | `id?`, `title?` | Names a tab, kept over the page's title; empty title: back to the page's. Without one, edits it in the sidebar |
| `tabs.recentNext` | | Previous Tab Used (⌃Tab): holding ⌃, each Tab goes further back; letting go switches |
| `tabs.recentPrevious` | | Next Tab Used (⌃⇧Tab): the same list the other way, from the tab used longest ago |
