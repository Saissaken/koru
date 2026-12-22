| Id | Arguments | What it does |
|---|---|---|
| `profiles.setProxy` | `host`, `port`, `type?`, `username?`, `password?`, `profile?` | Sends a profile's pages and containers through an HTTP (`http`, default) or SOCKS5 (`socks5`) proxy; the password goes to the Keychain; default the active profile |
| `profiles.clearProxy` | `profile?` | The profile goes through the Mac's own network settings again, and its proxy password leaves the Keychain |
