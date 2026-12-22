| Id | Arguments | What it does |
|---|---|---|
| `import.sources` | | Browsers on this Mac to import from (Arc, Chrome, Safari), with spaces and profiles, as JSON (you only) |
| `import.arc` | `spacesAs?`, `signIns?` | Arc's spaces as profiles (or `spacesAs=folders`), pinned tabs with folders, open tabs, favorites, history, bookmarks and sign-ins (you only) |
| `import.arcFolders` | `signIns?` | Same as `import.arc spacesAs=folders`: one profile per Arc profile, a folder per space (you only) |
| `import.chrome` | `signIns?` | Each Chrome profile as a Koru profile with history, bookmarks and sign-ins (you only) |
| `import.fromBrowser` | `browser`, `signIns?` | Dia, Brave, Edge, Vivaldi, Firefox, Zen or Orion (or any `import.sources` id) like `import.chrome` (you only) |
| `import.safari` | `signIns?` | Safari's history, bookmarks, Reading List and sign-ins as a profile; needs Full Disk Access (you only) |
