## Tabs and hibernation

- Pages draw (layout, paint, animation frames) about 60 times a second on 120 Hz displays, like
  Safari; scrolling stays at 120 Hz. A heavy page does half the work and uses less battery.
- Tabs are saved per profile and restored at launch. A tab's web view is created only when the
  tab is first shown.
- Tabs unused for 15 minutes (Settings › Performance, `settings.hibernation`) release their
  web view and reload when you come back. Tabs playing media or using the camera, microphone or
  screen are kept awake. Sleeping tabs look dimmed in the sidebar.
- A tab with text you typed and haven't sent (a form field, a reply box) stays awake.
- Sites that keep your sign-in in the tab itself (`sessionStorage`, like Microsoft 365) stay
  signed in after a nap: the storage is kept in memory while the tab sleeps, never on disk, and
  put back when the same site loads in that tab again (within 15 seconds of waking, only into
  an empty storage). Closing the tab forgets it.
- At most 30 tabs a profile stay awake: past that, the least recently used go to sleep first. When
  macOS reports low memory, tabs unused for a minute sleep right away; when it's critical, every
  tab not on screen does (still sparing ones playing media). Turning hibernation off turns all of
  this off. To sleep tabs right away, see [Sleep tabs on demand](sleep-tabs.md); for tabs that
  burn CPU, [Tabs that burn CPU](cpu-hungry-tabs.md).
- ⌘W closes, ⌘⇧T reopens, ⌃Tab and ⌘1–⌘9 switch ([Tab keys](tab-keys.md)).
- The tab you switch to scrolls into view in the sidebar.
- Clicking, closing and dragging tabs in the sidebar runs the same commands as the keyboard and
  agents (`tabs.select`, `tabs.close`, `tabs.move`); so do favorites and profiles.
- Each tab keeps its back and forward history across restarts, naps and ⌘⇧T, in one file a tab
  in the profile's `TabHistory/` folder (WebKit's own saved state, at most 512 KB a tab). Only
  tabs whose page changed are written, off the main thread, and a tab's file is read when its
  page is first shown. An older `TabHistory.json` is moved to the folder once.
- A tab that isn't on screen can't interrupt you: its `alert()`, `confirm()` or `prompt()` waits,
  with a dot on the tab (or its favorite tile), and shows when you go back to it. The page waits
  too, as it would for any dialog, and stays awake. Closing the tab answers Cancel. An agent
  working in the tab answers instead (`page.dialog`).
- Links opened from a page (⌘-click or a new window) go right below it, in the order you
  opened them. Close one you went to straight away and you're back on the page that opened it;
  after using another tab, closing picks the tab you used last.
- ⌘⇧T puts the tab back where it was in the list. ⌘Z does it too (Edit › Undo Close Tab) when
  nothing typed in the page is waiting to be undone, like Safari. Agents' closes aren't undoable.
- Press and hold Back or Forward, or right-click it, to list the tab's earlier or later pages,
  nearest first (at most 20, like Safari). ⌘T offers each as "Back to…" or "Forward to…"
  (`page.goToHistory`); `page.history` lists them as JSON for agents and scripts.
- Pointing at a link shows its address in a small pill at the bottom of the page, after 0.25 s,
  so sweeping across a page shows nothing. It follows the pointer from link to link at once and
  lingers 0.2 s between links, so it never flickers; it moves to the other corner when the pointer
  is over it and never takes clicks. The site part is shown as is, never decoded, so a link
  can't pass for another site; `javascript:` links show nothing. Timing: `LinkPreview`.
