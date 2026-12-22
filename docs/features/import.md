## Import from other browsers

- A card at the bottom of the sidebar offers it until you import or close it; ⌘T "Import from
  Arc", "Import from Chrome", "Import from Safari", "Import from Another Browser" and the
  `import.*` commands do the same. Dia, Brave, Edge and Vivaldi import like Chrome
  (`import.fromBrowser browser=brave`). Firefox and Zen do too, each profile with history,
  bookmarks and sign-ins, with no Keychain prompt (`import.fromBrowser browser=firefox`).
  Orion brings its default profile's history, bookmarks, Reading List and sign-ins.
- **Arc:** each space becomes a profile (or, with `spacesAs=folders`, one profile per Arc
  profile with a folder per space; ⌘T "Import Arc Spaces as Folders"). What Arc kept pinned arrives pinned: above the
  line, in its nested folders (collapsed), with the names you gave it, safe from Clean Up and the
  Archive. Open tabs are everyday tabs below the line. Favorites (Arc's top grid) go to every profile made
  from that Arc profile. History, bookmarks and sign-ins come from the Arc profile the space uses.
  Only Arc's files are read: Arc doesn't need to run or open. Without its spaces file, each Arc
  profile still brings its history, bookmarks and sign-ins.
- Imports from Arc made before its pinned tabs stayed pinned are put right once, at launch
  (`ArcPinRepair`): Koru reads Arc's file again, pins those tabs where they are and brings back the
  ones Clean Up or the Archive closed, without duplicates. Without Arc's file nothing changes.
- **Chrome:** each Chrome profile becomes a Koru profile with its history, bookmarks and
  sign-ins. **Safari:** one profile with history, bookmarks, Reading List and sign-ins; Koru
  needs Full Disk Access (it opens that page of System Settings when it's missing).
- Sign-ins: Chrome and Arc encrypt cookies with a key in the login Keychain ("Arc Safe Storage").
  macOS asks once whether Koru may read it; the key is used in memory for that import only. Cookies
  go straight into the new profile's WebKit data store; results show counts, never values.
- Only you can import: agents can't run `import.*` (they would trigger the Keychain prompt and
  read every sign-in). Imported cookies are kept like the ones you make in Koru, in the
  profile's WebKit data store, no longer under the other browser's Keychain key.
- Koru reads those folders through a read-only sandbox exception limited to them
  (`security/entitlements.txt`).
- Bookmarks are searchable from ⌘T like history (`ProfileLibrary.bookmarks`, up to 20,000).
  The other browser's files are copied before reading and never changed.
- When Koru still has its one empty profile, the first imported profile takes its place.
- Names already taken get the browser's name: "Work (Arc)".
