| Id | Arguments | What it does |
|---|---|---|
| `profiles.lock` | | Covers the window until Touch ID or the Mac's password unlocks it: the active profile, or the private window |
| `profiles.unlock` | | Asks for Touch ID or the Mac's password and uncovers the window |
| `profiles.setLock` | `profile?`, `enabled?` | Whether a profile locks by itself at launch and after time away; default the active profile, toggled |
| `settings.lockPrivateWindows` | `enabled?` | Whether private windows lock by themselves after time away; toggles without `enabled` |
| `settings.lockAfter` | `minutes` | Time away before a lock: 1, 5, 15 or 60 minutes |
