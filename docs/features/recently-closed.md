## Recently closed tabs

- ⌘T with nothing typed lists the last three tabs you closed under your open tabs, marked
  "Closed". Return reopens one where it was, with its history, like ⇧⌘T.
- Typing finds closed tabs by title or address too. A page you just closed shows once, as the
  tab to reopen, not again from history; a page that's open again isn't offered.
- "Recently Closed Tabs" in ⌘T (`tabs.recentlyClosed`) lists every closed tab Koru keeps,
  latest first, and its field searches only them.
- Agents and the `koru` CLI get the list as JSON and reopen one with `tabs.reopen id`.
- Koru keeps the last 25 closed tabs per profile, with their Back history, across quits and
  updates (`RecentlyClosed.json` in the profile's folder). A private window keeps them only
  until it closes. Removing a container forgets its closed tabs; Clear History forgets them all.
