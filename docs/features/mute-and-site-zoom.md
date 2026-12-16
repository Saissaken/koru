## Mute a tab and zoom per site

- **Mute** (`tabs.mute`): a tab that plays sound shows a speaker at the end of its sidebar row.
  Click it to mute the tab; the speaker turns into a crossed-out one, and a second click lets
  the tab play sound again. Also in the tab's right-click menu, in ⌘T ("Mute or Unmute Tab")
  and for VoiceOver as an action of the row.
- Muting works like Safari's: the page keeps playing, in every frame and Web Audio too, and it
  can't see or undo it. The camera and microphone are not touched. A muted tab stays muted when
  it sleeps and wakes up, until Koru quits.
- **Zoom per site** (`site.zoom`): Zoom In, Zoom Out and Actual Size (⌘+, ⌘−, ⌘0) change the
  whole site, not one tab: every open tab of the site follows, and the site opens at that size
  next time. 100% forgets it. ⌘T "Zoom for This Site" picks a size from 50% to 200%;
  `site.zoom` takes 50 to 300.
- A site is its host with the port, like permissions: `www.example.com` and `example.com` keep
  their own zoom. Pages without a site (files, blank tabs) zoom alone and aren't remembered.
- Each profile keeps its own zooms, in `Profiles/<id>/Zoom.json`. A private window remembers
  them only until it closes. Agents can't mute or zoom: those stay the user's choice.
