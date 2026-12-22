## Lock with Touch ID

- Off until you pick something: Settings › Privacy › Lock with Touch ID lists each profile and
  private windows, and how long away before they lock (1, 5, 15 or 60 minutes, default 5).
  The same from ⌘T: "Lock Profile with Touch ID" (`profiles.setLock`), "Lock Private Windows with
  Touch ID" (`settings.lockPrivateWindows`), "Lock After" (`settings.lockAfter`).
- A profile you pick is covered at launch and when you come back to Koru after that long away
  (Koru in the background, the screen asleep or the Mac locked all count). A private window locks
  the same way while it's open; a new one starts unlocked.
- "Lock Profile Now" (`profiles.lock`) covers the window at once, whatever the settings.
- The cover hides the whole window, sidebar too, and takes the keyboard. It asks for Touch ID
  (or the Mac's password) as soon as it shows; the button asks again. While locked, only
  unlocking, switching to another profile and closing the private window run.
- Locking closes the Library, the Task Manager and Settings, which show the profile's history,
  tabs and sites in windows of their own, and hides a site's permission question. Agents wait
  while the window is locked, and also while the profile they work in is locked with the window
  showing another one. Koru doesn't ask to connect a new agent app while locked, and a locked
  profile's sign-ins can't be shared with agents from another profile's window.
