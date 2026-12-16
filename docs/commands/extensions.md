| Id | Arguments | What it does |
|---|---|---|
| `extensions.list` | | Installed Chrome extensions: id, version, on or off, what they can reach (agents) |
| `extensions.install` | `source?` | Installs from a Web Store link or id, a folder, `.zip` or `.crx`; without one, the Web Store page you're on or a file picker |
| `extensions.remove` | `extension` | Uninstalls an extension and its data |
| `extensions.toggle` | `extension`, `enabled?` | Turns an extension on or off |
| `extensions.use` | `extension` | Opens the extension's popup for the current page (its toolbar button in Chrome) |
| `extensions.options` | `extension` | Opens the extension's settings page in a new tab |
