| Id | Arguments | What it does |
|---|---|---|
| `extensions.list` | | Installed Chrome extensions: id, version, on or off, what they can reach (agents) |
| `extensions.install` | `source?` | Installs from a Web Store link or id, a `.crx`, or a folder or `.zip` in developer mode; without one, the Web Store page you're on or a file picker |
| `extensions.remove` | `extension` | Uninstalls an extension and its data |
| `extensions.toggle` | `extension`, `enabled?` | Turns an extension on or off |
| `extensions.use` | `extension` | Opens the extension's popup for the current page (its toolbar button in Chrome) |
| `extensions.options` | `extension` | Opens the extension's settings page in a new tab |
| `extensions.developerMode` | `on?` | Turns extension developer mode on or off (without `on`, switches): lets unsigned folders and `.zip` files be installed. Off by default (you only) |
| `extensions.command` | `command` | Runs one of an extension's own commands (`commands` in its manifest) on the current page; `command` is `extension/name`, like `vimium/_execute_action`. Its keyboard shortcut runs it too (you only) |
| `extensions.siteAccess` | `extension`, `access?`, `sites?` | Which sites an extension may read and change: `all` it asks for, `click` (a site you use it on, for an hour) or `sites` with a comma-separated list; without `access`, switches between all and click (you only) |
| `extensions.checkUpdates` | | Asks the Chrome Web Store for newer versions of the extensions installed from it and installs them, keeping their data and what you allowed; Koru also checks once a day (you only) |
