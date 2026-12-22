| Id | Arguments | What it does |
|---|---|---|
| `downloads.show` | | Shows or hides the downloads panel (⌥⌘L) |
| `downloads.hide` | | Closes the downloads panel (its close button, Esc) |
| `downloads.list` | | Downloads with ids, files, progress, time left and state; agents see only the ones they started |
| `downloads.start` | `url` | Downloads an address to the Downloads folder; in ⌘T, the current page |
| `downloads.open` | `id` | Opens a finished download |
| `downloads.reveal` | `id` | Shows a download in Finder |
| `downloads.cancel` | `id` | Stops a download in progress |
| `downloads.clear` | | Removes ended downloads from the list; files stay. Undo for 5 seconds |
| `downloads.resume` | `id` | Starts a failed or cancelled download again (Retry), in the profile it came from, from where it stopped when possible |
