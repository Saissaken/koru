## Private browsing

- Private works like a temporary profile: hover the profile icons at the foot of the sidebar and an
  eye icon appears next to them; click it, or press ⌘⇧N (File › New Private Window, ⌘T **New Private
  Window**, `private.open`), and the window turns private. The sidebar is tinted and a **Private** badge takes the place of the profile icons.
- A private window has its own in-memory website data store (`WKWebsiteDataStore.nonPersistent()`):
  cookies, sign-ins and site data from your profiles aren't there, and its own never reach them.
- Nothing is written to disk: no Session.json, no history, no Permissions.json, no site icons (they
  are fetched without cookies or cache and kept in memory). Downloads work and save to your
  Downloads folder, but they are never written to the downloads list on disk. Permission
  choices last until you leave. Sites can't show notifications. Favorites, profile switching and the
  ad blocker's per-site switch are refused, since they would write the private site into a profile.
- Agents never see it: `tabs.list`, `page.read` and the rest keep working in the profiles behind it,
  and `history.search` and `permissions.list` answer from the active profile. Follow doesn't leave
  the private window. Private browsing isn't a profile and isn't in Profiles.json.
- **Close** on the badge, ⌘T **Close Private Window** (`private.close`), ⌘W with no tab left or closing
  the window discards every private tab, cookie and permission and shows your profile again.
  Quitting discards it too: a private window is never restored.
- Why a mode of a window rather than a window of its own: a window shows one session, and swapping
  it for a temporary one reuses the sidebar, command bar, split view and features unchanged. With
  several windows ([Windows](windows.md)), the window that turned private stays private and the
  others keep their profiles. Your profile's tabs are waiting, untouched, when you leave.
