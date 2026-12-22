| Id | Arguments | What it does |
|---|---|---|
| `window.new` | `profile?` | ⌘N: opens a window on the next profile without one, or on `profile` (name or id); a profile that has a window brings it to the front. With every profile in a window, opens another on the profile in front, with its own selected tab (you only) |
| `tabs.moveToWindow` | `id?`, `window?` | Moves the tab (default: the current one) to another window, number `window` (1 = oldest; default: the next), selected there, and brings that window to the front; the page opens again with that window's profile (you only) |
