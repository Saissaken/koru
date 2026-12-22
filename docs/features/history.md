## History

- Each profile keeps the pages it visited (web pages only) in `History.json`, on this Mac only.
  It's read in the background at launch, so the first window doesn't wait for it.
- Up to 5,000 pages, most recent first; a reload within 30 seconds isn't another visit.
- Clear History… (History menu, ⌘T, Settings › Websites) asks first and forgets the last hour, today,
  today and yesterday, or all. Agents can search history (`history.search`) but not clear it.
