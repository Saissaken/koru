## Look

- Built with the macOS 26 SDK, so on macOS 26 and later every system control, the Settings
  sidebar and toolbar use Liquid Glass. The command bar is a glass panel
  (`glassEffect`); on macOS 15 they fall back to a translucent material. The smoke test fails if
  the app is built with an older SDK.
- In the sidebar, the address pill, favorite tiles, the active profile and Restart to Update sit
  on interactive glass; the open favorite is tinted with the accent color. What's New is a glass
  card.
- Toasts stay longer for longer text, such as an error: from 1.6 seconds up to 5.
- Downloads, the command bar, toasts and What's New are glass cards; nearby glass (favorite tiles,
  the controls at the foot of the sidebar) is grouped in a `GlassEffectContainer`.
- Motion comes from one place (`BrowserUI/Motion.swift`): short springs (0.2–0.3 s, little
  bounce). New tabs grow in, closed ones fade out and the rest slide up; the selection glides
  between tabs, ⌘T results and profiles; ⌘T rises into place and sinks away; cards and bars slide
  in at the foot of the sidebar; toasts and Downloads drop in from the top. With Reduce Motion on, everything
  fades in place and the sidebar appears without sliding. The page card's corners round and square
  in step with the sidebar sliding in and out.
- A 2 pt accent line runs along the top of the page while it loads, with or without the sidebar.
  When the page is done it runs to the end, then fades. With square card corners (no sidebar) it
  spans the full width.
- With no tabs, the page card says "No Open Tabs" with the key for ⌘T, a New Tab button and
  Reopen Closed Tab (`tabs.reopen`, dimmed when there's nothing to reopen).
- Sidebar buttons (back, forward, reload, a tab's ✕, the private window's Close) light up under
  the pointer and darken while pressed. Reload turns into Stop while the page loads (`page.stop`).
- Accessibility: see [features/accessibility.md](accessibility.md).
- `-UXScreenshots YES` (debug builds) saves every main screen in Light and Dark; CI uploads them as
  `ux-screenshots`. Findings and their status: [audits/UX_AUDIT.md](../audits/UX_AUDIT.md).
- The app icon is an Icon Composer file (`App/AppIcon.icon`): a fern frond unfolding, which
  macOS renders in Liquid Glass with dark, clear and tinted versions. See [BRAND.md](../BRAND.md).
