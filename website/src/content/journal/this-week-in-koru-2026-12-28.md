---
title: "This week in Koru: December 21 to 28, 2026"
description: "Koru 331 is now Stable, with more than one window, live folders, tab notes and extension updates. Here is what is still Nightly only."
date: 2026-12-28
author: The Koru team
tags: [weekly, release-notes, mac, arc, keyboard, privacy]
draft: false
faq:
  - q: "What is the current Stable version of Koru?"
    a: "Koru 331, promoted to Stable on December 22, 2026. Before that, Stable was Koru 25. It runs on Apple silicon and Intel Macs with macOS 15.4 or later."
  - q: "My pinned tabs from Arc did not arrive pinned. What can I do?"
    a: "Koru 331 has this problem. Build 367 and later, in Nightly today, fix it and also repair earlier imports if Arc's file is still on your Mac. Nightly runs on Apple silicon only."
  - q: "Can I open two windows in Koru?"
    a: "Yes. In Stable, ⌘N opens a window on another profile. A second window on the same profile is in Nightly only."
  - q: "When will the Nightly changes reach Stable?"
    a: "There is no date for the next Stable release. A build becomes Stable once it has been promoted after testing."
---

The main change in Koru this week is that Koru 331 became the Stable release on December 22, 2026. Stable users moved up from Koru 25 and now have more than one window, live folders, notes on tabs, and Chrome extensions that update themselves. Nightly went further, up to build 384, with more languages, a file viewer, and a fix for pinned tabs imported from Arc.

## What is in Stable now

Everything in [last week's post](/koru/journal/this-week-in-koru-2026-12-21/) is now in Stable, including pinned tabs, link hints, and the Touch ID lock. So is every change since then up to build 331. These are the ones we think you will notice most.

**Windows and tabs**

- **More than one window.** ⌘N opens a window on another profile. Drag a tab onto another window to move it there.
- **Live folders.** ⌘T › New Live Folder fills a sidebar folder from your GitHub pull requests, review requests or issues, or from an RSS or Atom feed. New items get a dot.
- **Notes on tabs.** Right-click a tab › Add Note… to say why it is open.
- **Sleeping tabs stay readable.** A copy of the page shows right away while the tab reloads.
- **Open Link Beside** puts a link next to the page in split view.

**Extensions**

- Chrome Web Store pages have an **Add to Koru** button.
- Extensions from the store update themselves once a day.
- Extension keyboard shortcuts work, and each extension command is in ⌘T. Koru's own keys win a conflict.
- You choose which sites an extension may use: all, on click, or only the ones you list.

**Privacy and safety**

- A proxy for each profile, HTTP or SOCKS5.
- Cookies and website data can be cleared when Koru quits, except for sites you keep. It is off by default.
- If an update goes wrong, ⌘T **Go Back to Previous Version** restores the one you had. Your profiles and tabs stay.

**Agents**

- Koru asks you before an agent sends a payment or sign-in form. This includes the `koru` command line tool.
- ⌘T **Ask Claude About This Page** opens a new chat in the Claude app about the current tab. Nothing is sent until you press Return.

## What is in Nightly only

Builds 332 to 384 are not in Stable. Nightly runs on Apple silicon Macs only.

**If you came from Arc.** In Koru 331, tabs you had pinned in Arc are imported, but they do not arrive pinned. Build 367 and later fix that. They also repair earlier imports, pinning those tabs again and bringing back the ones Clean Up closed, as long as Arc's file is still on your Mac. Folders can now hold pinned tabs above the line. If you have not moved yet, start with [leaving Arc](/koru/journal/leaving-arc/).

**If you use the keyboard.** Shortcuts such as ⌘[, ⌘], and ⌘1 to ⌘9 now work on Spanish, Latin American, German, and French keyboards. Once every profile has a window, ⌘N opens a second window on the profile in front, with its own selected tab and split.

**Also new**

- Markdown, JSON, CSV, and code files open formatted in a tab. A **Raw** button shows the text.
- More languages, including Arabic and Hebrew laid out right to left. Stable has 11 translations.
- Fixes for the sidebar with six or more profiles.
- Less work in the background during fast downloads and while the sidebar's spinners are out of sight, which saves battery.
- Koru downloads as a disk image. Open it and drag Koru to Applications.

## Where Koru still falls short

- **Passkeys and security keys don't work yet.** Koru tells sites it has no passkey support, so they offer your password first.
- **Some extensions can't do everything.** Native messaging is not possible, so a password manager extension can't talk to its Mac app. Sign in inside the extension instead. There are no permanent toolbar buttons.
- **A proxy does not hide everything.** HTTP/3 and WebTransport connections go straight to the site, and private windows use the Mac's settings. A VPN is the private option.
- **GitHub live folders list public repositories only.** Koru reads GitHub's public search and uses no token.
- **Intel Macs wait longer.** The Arc pinned tab fix and the rest of the Nightly list reach them only with a Stable release, and we have no date for the next one.

## What to do next

Open Settings › Updates to see your channel, then press ⌘T and type "Release Notes" to read every line.
