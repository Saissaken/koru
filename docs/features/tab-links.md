## Copy tabs as Markdown, save them to a folder

- ⌘T › Copy Tabs as Markdown Links (`tabs.copyAsMarkdown`) copies the current tab as
  `[Title](address)`. With several tabs picked (⌘-click, ⇧-click), it copies all of them as a
  list, one per line, top to bottom. The title is the tab's name if you gave it one.
- ⌘T › Save Tabs to Folder (`tabs.saveToFolder`) asks for a Finder folder, where you can make a
  new one, and saves each tab as a link file (`.webloc`) named after its title. Double-click
  one to open the page. Files already in the folder are never replaced: a new one gets " 2".
- Right-click picked tabs: Copy N Links as Markdown and Save N Tabs to Folder.
- Addresses lose tracking parameters, as with Copy Link. Blank tabs are skipped.
