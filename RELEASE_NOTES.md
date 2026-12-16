# Release notes

Short and for people. Every change someone would notice gets one line under **Unreleased**,
starting with **New**, **Improved** or **Fixed**. Every build has one number, which is its
version (Koru 21, Koru 22…); when a build ships, the release moves its lines under that number.
Koru shows these lines after an update; the website will use them too.

## Unreleased

- Improved: One number per version: Koru 21, Koru 22… Stable is a build we picked after testing it.
- Improved: What's New now appears at the bottom of the sidebar and stays until you close it.
- Improved: Updates download quietly. "Restart to Update" appears in the sidebar; Koru never restarts on its own.
- Fixed: ⌘T puts the cursor in the search field right away.
- New: History. ⌘T finds pages you visited; ⌘T "Clear History" forgets them.
- New: Ad blocker, on by default. If a site breaks, ⌘T "Block or Allow Ads on This Site".
- Improved: Settings look like System Settings, with a sidebar and search, and fit on any screen.
- Fixed: Koru 0.1.0 could fail to open on some Macs.
- New: Release notes. After an update Koru shows what changed; ⌘T "What's New" shows it again.
- New: Split view. Two tabs side by side: ⌘\ or ⌘T "Split View"; drag the gap to resize.
- New: Agents can find, click, type, scroll and take screenshots on pages, in their own background tabs, without taking your focus.
- New: Agent profile. Give agents a profile of their own in Settings › Agents, so they never touch your tabs or sign-ins.

## 0.1.0

- New: Agents. Connect Claude, Claude Code or Codex in Settings › Agents; they work in their own background tabs.
- New: Follow and Stop. Watch what an agent does, live, or pause it.
- New: The `koru` command line, inside the app.
- New: Everything runs from ⌘T: type "sidebar", "reload", "dark" or "nightly".
- New: Dark pages for light sites, on by default.
- New: Profiles with separate sign-ins, favorites, sleeping tabs and the command bar.
- Fixed: Koru no longer crashes at launch, and updates no longer repeat.
