## Media

- Media keys and Control Center's Now Playing control the media that played last, in any tab
  (WebKit's own Now Playing, which Koru leaves in charge). Koru follows the same tab
  (`MediaFocus`): ⌘T "Play or Pause Media" (`media.playPause`) pauses or resumes it and
  "Go to Tab Playing Sound" (`media.showPlaying`) switches to it, in any profile. Muted videos
  don't count; agents' tabs never take over.
- Picture in Picture on demand: ⌃⌘P, View › Picture in Picture or ⌘T "Picture in Picture"
  (`media.pictureInPicture`) pops the current tab's video out into a floating window that stays
  on top while you switch tabs or apps. Press it again to put it back. It picks the video that
  plays, the biggest on screen first, and works on sites that hide WebKit's own controls and in
  embedded players. With no video in front, it pops out the tab you hear. Never automatic:
  leaving a tab doesn't start it. A site that turns Picture in Picture off gets a short note.
  People only: agents can't open it.
