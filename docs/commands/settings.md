| Id | Arguments | What it does |
|---|---|---|
| `settings.open` | `pane?` | Opens Settings, optionally at `general`, `appearance`, `profiles`, `websites`, `privacy`, `performance`, `features`, `extensions`, `agents` or `updates` |
| `settings.searchEngine` | `engine` | `google`, `duckduckgo`, `brave`, `kagi`, `startpage` or `ecosia` |
| `settings.hibernation` | `minutes` | Minutes before tabs sleep: 0, 5, 15, 30, 60 |
| `settings.confirmQuit` | `enabled?` | Whether ⌘Q asks before quitting; toggles without `enabled` |
| `settings.swipeNavigation` | `enabled?` | Whether a two-finger swipe goes back and forward; toggles without `enabled` |
| `settings.httpsUpgrade` | `enabled?` | Tries `http://` addresses over HTTPS first, asking before HTTP (you only) |
| `settings.handoff` | `enabled?` | Whether the current tab shows up on your iPhone and iPad; never for private windows; toggles without `enabled` (you only) |
| `settings.sidebarPageColor` | `enabled?` | Whether the sidebar takes the page's theme color instead of the profile's; never in private windows; toggles without `enabled` (you only) |
| `settings.downloadFolder` | `path?` | The folder downloads go to; without `path`, a folder panel. A typed path must be one Koru may write to |
| `settings.askWhereToSave` | `enabled?` | Whether each download asks where to save; toggles without `enabled` |
| `settings.naturalLanguageCommands` | `enabled?` | Whether ⌘T offers to do what a sentence asks; toggles without `enabled` |
