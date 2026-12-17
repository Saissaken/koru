## Tabs that burn CPU in the background

- Every 15 seconds Koru reads how much processor time each background tab's web process used
  (the same number as Activity Monitor's CPU Time). A tab that keeps more than half a core busy
  for 30 seconds gets a notice naming it; if it keeps on for 2 more minutes, it goes to sleep, as
  with [Sleep Tab](sleep-tabs.md), and a second notice says so. It reloads when you open it.
- Opening the tab, or the tab calming down, starts over. Tabs on screen, tabs playing media,
  using the camera or microphone or holding text you typed, and tabs agents work in are never
  put to sleep this way.
- Tabs that share a web process (a page and a pop-up it opened) aren't judged: their use can't
  be told apart.
- Turning hibernation off (`settings.hibernation` 0) turns this off too.
