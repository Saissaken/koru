## Folders

- Right-click a tab › New Folder with Tab, or ⌘T › New Folder (`folders.create`), adds a folder
  to the sidebar. Folders brought over from Arc work the same way.
- Drag a tab onto a folder's header, or under one of its tabs, to put it in that folder; drag it
  above the folder, or among tabs outside folders, to take it out. Right-click › Move to Folder
  does the same (`tabs.moveToFolder`).
- Folders go inside folders, at any depth. Drag a folder's header onto another folder's header to
  put it inside, with its tabs and folders; drag a nested folder off its place onto no folder to
  bring it back to the top level. Right-click a folder › Move to Folder or Move Out of Folder does
  the same (`folders.moveToFolder`), and New Folder Inside makes one in it (`folders.create` with
  `in`). Each level sits a little further right; collapsing a folder hides everything inside it,
  and its number counts the tabs of the folders inside too. Arc's nested folders come in nested.
- Click a folder to collapse or expand it (`folders.toggle`). A collapsed folder still shows the
  tab you're on. The number beside it counts its tabs.
- Right-click a folder to rename it (`folders.rename`) or delete it (`folders.delete`). Deleting
  a folder keeps its tabs open, one level up.
- Folders with pinned tabs show above the line, the rest below it ([pinned tabs](pinned-tabs.md)).
- Folders, their order and which are collapsed are saved with the profile's tabs.
