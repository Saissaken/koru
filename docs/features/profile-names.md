## Profile names

- The sidebar's profile switcher shows only icons. Hovering one shows its name and its keys on a
  small glass label above it, after a short wait. Moving to the next icon glides the label over;
  with Reduce Motion it only fades. It stays inside the sidebar and truncates a long name.
- When the icons don't fit in one row they take as many even rows as they need, with "+" at the
  end of the last one (`ProfileIconRows`): six profiles are two rows at the default width. The
  switcher is never wider than the sidebar, and CI checks that in the running app (`sidebarFits`).
- VoiceOver reads each icon's name and keys.
- The sidebar's "+" asks for a name first: the field has focus, Return creates the profile, Esc
  cancels. Leaving it empty uses the suggested "Profile N".
- `profiles.new` takes the same name (`name`), without surrounding spaces; ⌥⇧⌘N still creates one
  right away with a suggested name.
