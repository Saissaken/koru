## Updates

- Sparkle checks every hour and downloads in the background. Updates are verified with an
  EdDSA signature.
- A downloaded update installs when you quit. Koru never restarts on its own and shows no
  dialog: a quiet "Restart to Update" line appears above the profiles (⌘T "Restart to Update").
  It lights up under the pointer and when pressed.
- The first time Koru opens after an update, confetti bursts from the bottom corners of
  every window and falls away in a few seconds. Never on a first install or a relaunch of the same
  build, never in the way of a click, and not at all with Reduce Motion on.
- After an update, a "What's New" glass card at the bottom of the sidebar shows the new lines
  from `RELEASE_NOTES.md` until you close it: the build and its date, then the lines grouped
  under New, Improved and Fixed, each in full width. The sidebar is where Koru tells you
  things; nothing covers the page. ⌘T "What's New" shows it again.
- "All Release Notes" on the card, or ⌘T "Release Notes", opens every build's notes in a
  glass panel, newest first, with a link to GitHub. Esc or a click outside closes it.
  The same lines are the body of each GitHub release; each build's section carries the day it
  shipped (`_2026-12-16_` under the heading).
- One number per build, and it is the version: Koru 21, Koru 22… Nightly gets every build;
  Stable gets the builds we promote after testing them, the very same files.
- Settings › Updates chooses **Stable** or **Nightly**.
- Without an Apple Developer ID the app is signed ad-hoc; the release re-signs Sparkle the same
  way and launches the published zip before publishing it.
- The download is `Koru.dmg`: a window with Koru, an arrow and the Applications folder, on the
  brand's light green. Drag, eject, done. Sparkle and Homebrew keep using `Koru.zip`, published
  next to it. The disk image is built without Finder (`scripts/dmg/`), so CI makes it headless;
  if it fails to build, that release ships the zip alone. Stable builds get a universal one.
- When an update goes wrong, ⌘T "Go Back to Previous Version" (`updates.rollback`, or the button
  in Settings › Updates) puts back the version you had before the last update and reopens Koru.
  Profiles, tabs and settings live outside the app, so they stay. Koru keeps one copy of itself,
  in its own storage, each time an update is ready, and macOS asks once for the folder Koru is in,
  since a sandboxed app can't change it otherwise. Afterwards updates skip the build you left
  until a newer one is out. Sparkle itself never installs an older build. The version put back
  waits until the one going away has quit before it opens your profiles; the going-away one leaves
  its process id in `Replaces.json` in Koru's storage, since macOS drops the launch arguments a
  sandboxed app passes to the app it opens.
