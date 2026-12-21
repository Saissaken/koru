---
title: "This week in Koru: December 16 to 21, 2026"
description: "What changed in Koru from December 16 to 21, 2026: Arc-style pinned tabs and folders, more browser imports, link hints, a Task Manager and Touch ID locks."
date: 2026-12-21
author: The Koru team
tags: [weekly, release-notes, mac, arc, keyboard, privacy]
draft: false
faq:
  - q: "How do I get the new features?"
    a: "Open Settings › Updates and choose the Nightly channel. Builds 26 to 234 shipped to Nightly this week. Stable users stay on Koru 25 until a build is promoted after testing."
  - q: "When will these changes reach Stable?"
    a: "We don't have a date. A build moves from Nightly to Stable once it has been promoted after testing. Koru 25, published December 16, 2026, is the current Stable build."
  - q: "Can Koru import from Firefox and Orion?"
    a: "Yes, in Nightly. Import from Firefox and Zen brings each profile with its history, bookmarks and sign-ins. Import from Orion brings history, bookmarks, Reading List and sign-ins."
  - q: "Where can I read every release note?"
    a: "Open ⌘T and type \"Release Notes\". It shows every build's notes in one place. You can also open it from What's New."
---

From December 16 to 21, 2026, Koru gained pinned tabs and folders in the sidebar, imports from seven more browsers, link hints on ⌘J, a Task Manager, and a Touch ID lock for profiles. All of it is in the Nightly channel today. Koru 25, published December 16, 2026, is still the Stable build.

Settings › Updates chooses Stable or Nightly. Builds 26 to 234 went to Nightly only this week, and each change reaches Stable once a build is promoted after testing. We won't promise a date. This is our first weekly post, so it picks the lines we think are most useful, out of 237 in the release notes.

## If you are leaving Arc

Arc stops working on December 22, 2026. If you haven't exported yet, [the export checklist](/koru/journal/arc-export-checklist/) says what to save and what each export leaves out. Koru's side of the move got several changes:

- **Pinned tabs, like Arc.** Drag a tab above the line to keep it there. ⌘W takes it back to its page instead of closing it, and it is never archived.
- **Folders inside folders.** Drag a folder's header onto another to nest it, at any depth. Drop a tab on a folder's header to file it there.
- **Import Arc Spaces as Folders** (⌘T) keeps each Arc profile in one Koru profile, with a folder for each space.
- **A fix for the Arc import.** History, bookmarks and sign-ins still come over when Arc's spaces file is gone, and Arc doesn't need to open.

Other browsers got importers too. Firefox and Zen bring each profile with its history, bookmarks and sign-ins. So do Dia, Brave, Microsoft Edge and Vivaldi. Orion brings history, bookmarks, Reading List and sign-ins. For the wider picture, see [Koru vs Arc](/koru/journal/koru-vs-arc/).

## If you like the keyboard

- **Link hints.** ⌘J puts letters on every link and button. Type them to click. ⇧⌘J opens the link in a new tab.
- **⌃Tab** switches to the tab you used before. Hold ⌃ to see recent tabs and go further back. ⌥⌘↓ and ⌥⌘↑ go to the next and previous tab.
- **Paste and go.** ⌥⌘V opens an address from the clipboard in a new tab. Other text is searched.
- **Site search with Tab.** Search once with a site's own search box, then type its name in ⌘T and press Tab to search it there: "amazon", Tab, "desk lamp".
- **Autocomplete.** ⌘T completes the address as you type, like Safari. "wiki" fills in wikipedia.org, selected, so Return opens it.

## If you keep many tabs open

- **Task Manager** shows which tab uses the most memory and processor, so you can put it to sleep or close it. Find it in the Window menu or ⌘T.
- **Sleep now.** Put one tab, or every other tab, to sleep from the right-click menu or ⌘T.
- **A notice for busy tabs.** A tab that keeps the processor busy in the background gets a notice, and goes to sleep 2 minutes later if it keeps on.
- **Archive.** Tabs you haven't used for 12 hours move to an Archive at the bottom of the sidebar. ⌘T still finds them. Change the time or turn it off in Settings › Performance.
- **Split view holds up to four tabs.** Drag a tab from the sidebar to the edge of the page to add it.

## Privacy and security

- **Touch ID lock.** Lock a profile or private windows. After a while away, the window stays covered until you unlock it (Settings › Privacy).
- **Containers.** Open a tab with sign-ins of its own, so two accounts of the same site sit side by side in one profile (⌘T › Open in New Container).
- **Fingerprinting protection**, off by default. Settings › Privacy turns on Safari's protection, which adds noise to what sites read to tell your Mac apart.
- **WebRTC can't show your IP address**, even with a VPN. If a call doesn't connect, use Allow WebRTC on This Site.
- **Clean Copy Link.** It leaves out tracking parameters like utm_source, and you can keep them for a site that needs them.
- **New search engines:** Brave Search, Kagi, Startpage and Ecosia, in Settings › General or with Search With in ⌘T.

## For people who use agents

- Agents answer a page's alert, confirm and prompt in their background tabs with `page.dialog`, instead of the page getting a silent Cancel.
- Agents can read the network requests of their tabs with `page.network`.
- Fixed: agents can no longer reach your tabs, downloads or watched pages through the AI, download and watch commands.

## Where Koru still falls short

- **Nightly only.** None of this is in Stable yet. Nightly builds are for Apple silicon Macs only, so they ship faster. Stable builds still run on Intel Macs.
- **Passkeys don't work in Koru yet.** Sites now stop offering passkeys that can't work and show your password sign-in first. If one asks anyway, Koru says why.
- **Fingerprinting protection may break some sites.** It is off by default; turn it on in Settings › Privacy if you accept that.
- **Chrome extensions have limits.** You can install them from the Chrome Web Store, a folder, a .zip or a .crx. Not yet built: automatic updates, native messaging (password managers' apps), extension keyboard shortcuts and context menu items. There are also no permanent toolbar buttons. You open an extension from ⌘T.

## What to do next

Switch to Nightly in Settings › Updates to try these today, or press ⌘T and type "Release Notes" to read every line.
