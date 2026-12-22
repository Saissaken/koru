| Id | Arguments | What it does |
|---|---|---|
| `sites.setProfile` | `profile`, `site?` | A site (and its subdomains) always opens in a profile; default the current site |
| `sites.clearProfile` | `site?` | Removes a site's profile rule; default the current site |
| `sites.setProfileForApp` | `profile`, `app?` | Links from an app (name or bundle id) always open in a profile; default the app that sent the last link |
| `sites.clearProfileForApp` | `app` | Removes an app's profile rule |
| `sites.list` | | Site and app → profile rules as JSON (agents) |
