| Id | Arguments | What it does |
|---|---|---|
| `folders.create` | `name?`, `id?`, `in?` | Adds a sidebar folder, "New Folder" by default, inside folder `in` if given; with a tab id, puts that tab in it |
| `folders.rename` | `name`, `newName?` | Renames a folder and the folders inside it; without a new name, edits it in the sidebar |
| `folders.delete` | `name` | Removes a folder; its tabs stay open, one level up |
| `folders.toggle` | `name`, `collapsed?` | Collapses or expands a folder; default the opposite of now |
| `folders.moveToFolder` | `name`, `folder?` | Moves a folder, with its tabs and folders, into another folder (made if needed); without one, to the top level. |
| `folders.place` | `name`, `section`, `before?`, `beforeFolder?`, `folder?` | Moves a folder, with everything in it, to an exact place: `section` is `pinned` or `tabs`, before a tab or another folder (default: last), inside `folder` if given; in the sidebar, drag its header (you only) |
| `tabs.moveToFolder` | `id?`, `folder?` | Files a tab in a folder, made if needed; without a folder, takes it out. In the sidebar, drag it under a folder's tab or onto its header |
| `folders.createLive` | `github?`, `list?`, `feed?`, `name?` | Adds a live folder that fills itself from a GitHub login's open pull requests (`list` `pullRequests`, default), review requests (`reviewRequests`) or assigned issues (`issues`), or from an RSS or Atom `feed`; checks every 30 minutes. Without a source, asks for one |
| `folders.refresh` | `name?` | Checks one live folder, or all of them, now |
