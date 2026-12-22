## Sleep tabs on demand

- Right-click a tab › Sleep Tab (`tabs.sleep`), or ⌘T "Sleep Tab", releases its page now, without
  waiting for hibernation. It keeps its place, title and history and reloads when you open it.
  Putting the tab on screen to sleep switches to the tab you used before it; one in a split view
  ends the split and leaves the other tab on screen. The only tab stays awake.
- A page that doesn't answer within 2 seconds (stuck in a loop) still goes to sleep.
- Sleep Other Tabs (`tabs.sleepOthers`) does it for every other tab of the profile. Tabs on
  screen, playing media, using the camera or microphone, holding text you typed, or used by an
  agent stay awake; a toast says how many slept.
- Both are for you, not for agents. They work the same with hibernation turned off.

## Sleeping tabs stay readable

- When a tab goes to sleep (hibernation, Sleep Tab or Sleep Other Tabs), Koru keeps a static copy
  of its whole page: a PDF in the caches folder, one file a tab, taken after the tab is asleep so
  sleeping never waits for it. A private window keeps none; neither does a tab that sleeps because
  the Mac is short of memory. At most 10 copies are taken at once, and copies over 25 MB are dropped.
- Opening the tab shows the copy at once, where you were scrolled, while the page reloads behind
  it. It scrolls with the trackpad, the scroll bars and the arrow, space and page keys. A click,
  any other key, or ⌘T **Show Live Page** (`tabs.showLivePage`) shows the live page. A reload
  that lands somewhere else, like a sign-in page, ends the copy too.
- A copy is deleted when the live page shows, when the tab closes, and at the next launch.
