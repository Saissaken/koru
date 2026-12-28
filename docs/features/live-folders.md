## Live folders

- ⌘T › New Live Folder (`folders.createLive`) adds a sidebar folder that fills itself. Pick what
  it lists and type one thing:
  - **GitHub: My Pull Requests, Review Requests, or Issues Assigned to Me.** Type your GitHub
    login. Koru reads GitHub's public search (`api.github.com`) with no token and stores none, so
    it lists public repositories only.
  - **RSS or Atom Feed.** Type the feed's address. RSS 2.0, RSS 1.0 and Atom work.
- Each item is a tab in the folder, asleep until you open it: at most 25, in the source's order,
  with later ones at the end. The folder shows an antenna instead of a folder icon.
- Koru checks every live folder every 30 minutes while it runs (longer after a failed check, up
  to 4 hours). New items open as tabs with a dot; opening the tab takes the dot away. Items that
  leave the source (merged, closed, dropped off the feed) close their tab, unless it's the tab on
  screen. A tab you closed doesn't come back, and tabs you put in the folder yourself stay.
- Right-click a live folder › Check Live Folder Now, or ⌘T › Check Live Folders Now
  (`folders.refresh`), checks now.
- Rename, nest, collapse or delete a live folder like any other; its source goes with it. Live
  folders are saved with the profile's tabs. A private window has none.
- The request carries no cookies and nothing of yours but the login or address you typed. Koru
  reads at most 5 MB of the answer, and a feed that declares XML entities isn't read.
