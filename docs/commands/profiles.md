| Id | Arguments | What it does |
|---|---|---|
| `profiles.list` | | Profiles as JSON (agents) |
| `profiles.switch` | `profile` | Switches profile by id or name |
| `profiles.new` | `name?` | Creates a profile and switches to it |
| `profiles.export` | | Saves a backup of the active profile |
| `profiles.import` | | Adds a profile from a backup |
| `profiles.switchPosition` | `position` | Switches to profile 1–9 (⌃1–⌃9) |
| `profiles.move` | `profile`, `index` | Moves a profile to a position; ⌃1…⌃9 follow; in the sidebar, drag it |
| `profiles.setColor` | `color`, `profile?` | Tints the sidebar with a profile's color (blue, green… or none); default the active profile |
| `profiles.next` | | Switches to the next profile (⌥⌘→, or swipe left with two fingers on the sidebar) |
| `profiles.previous` | | Switches to the previous profile (⌥⌘←, or swipe right with two fingers on the sidebar) |
| `profiles.rename` | `name?`, `profile?` | Renames a profile; without a name, asks for one; default the active profile (you only) |
| `profiles.delete` | `profile` | Deletes a profile with its tabs, sign-ins, cookies and website data; the menu, ⌘T and Settings ask first; the last profile stays (you only) |
| `profiles.setSymbol` | `symbol`, `profile?` | Changes a profile's sidebar icon to one Settings offers (person.crop.circle, briefcase, house…); default the active profile (you only) |
