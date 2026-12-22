---
title: "Arc stops working in five days: what to save tonight"
description: Arc stops working on December 22, 2026. A checklist of what to export from Arc before then, whichever browser you move to, and what each export leaves out.
date: 2026-12-17
updated: 2026-12-22
author: The Koru team
tags: [news, timely, arc, migration, guide]
draft: false
faq:
  - q: When does Arc stop working?
    a: Arc for Mac and Windows stops working on December 22, 2026, according to MacRumors. Do your exports before then, while Arc still runs.
  - q: Can I still request a copy of my Arc account data?
    a: No. MacRumors reports that December 15 was the last day to request it. That copy also leaves out locally stored browsing history and passwords, so export those yourself.
  - q: Does Arc's export include my passwords and history?
    a: No. The export in Arc's settings is a Markdown list of links to your Spaces, pinned tabs, and folders. Passwords come from the password page in each profile, and history needs an import into another browser while Arc still runs.
  - q: Is there a way to export Boosts?
    a: We couldn't find an official one. Open each Boost you wrote and copy its code somewhere safe.
---

Arc for Mac and Windows stops working on December 22, 2026. Tonight, export your Spaces and
pinned tabs as a list of links, save your passwords to a password manager, export your Easels,
and copy the code of any Boosts you wrote. Do it in Arc, per profile, while it still runs.

This list is useful whichever browser you choose next. Each step says what it saves and what it
leaves out.

## What has already closed

December 15 was the last day to request a copy of your Arc account data, according to
[MacRumors](https://www.macrumors.com/2026/12/14/arc-browser-mac-will-stop-working-december-22/).
That copy never included browsing history or passwords stored on your Mac. So the rest of this
list is about what lives on your Mac, and only you can save it.

## Export your Spaces and tabs

1. In Arc, open **Arc > Settings**, then **Advanced**.
2. Click **Export Data**, pick a location, and click **Save**.

You get a Markdown file named "Arc Data Export.md". It has one section per Space, with your
Favorites, pinned tabs, folders, and other sidebar tabs as links, as the
[Arc Help Center](https://resources.arc.net/hc/en-us/articles/25583851606039-How-Do-I-Export-my-Pinned-and-Favorite-Tabs-in-Arc-to-Another-Browser)
describes. It is a list of links, not a bookmarks file, so no browser will read it as bookmarks.
Think of it as a record you can search later.

## Save your passwords

Passwords are the easiest thing to lose, because the account export doesn't include them. Each
Arc profile has its own list, so repeat these steps for every profile:

1. Press ⌘, to open Settings, and choose **Profiles**.
2. Pick a profile and click **Password**. This opens Arc's password page, which Arc says is
   Chromium's.
3. Look for an export option in that page's settings. Chromium's password manager can export to
   a file, as the
   [Google Chrome Help page](https://support.google.com/chrome/answer/13068232) explains. We
   haven't confirmed that Arc shows the same menu, so check what yours offers.

An exported file is plain text, and every password in it is readable. Import it into your
password manager, then delete the file, including from the Trash.

## Export your Easels

If you use Easels, update Arc to version 1.171.0 or later. Press ⌘⇧L, select **Easels**, and
click **Export All Easels**. Each Easel is saved as a web page. According to
[9to5Mac](https://9to5mac.com/2026/12/14/firefox-makes-it-easier-to-switch-from-arc-before-next-weeks-shutdown/),
Easels can't be recovered after the shutdown.

## Copy your Boosts

We found no official way to export Boosts. If you wrote any, open each one and copy its code
into a file you keep. A Boost is not a bookmark, so the export from the first step does not
include it.

## History, tabs, and sign-ins

The account copy left out history, and Arc's own export is a list of tabs, not history. The way
we know to keep it is to import it into another browser while Arc is still installed. Firefox 162 imports history, saved passwords, and pinned tabs from Arc on Mac
and Windows, and turns each Space into a bookmark folder, according to 9to5Mac. Dia, from The
Browser Company, imports Spaces, pinned tabs, history, and passwords, as MacRumors reports.
Browsing history and saved passwords live on your computer, so The Browser Company doesn't have
them.

Keep Arc installed until you have switched. Importers read Arc's own files.

## What about Arc Search on iPhone?

9to5Mac reports that Arc Search keeps working as a browser, but lost its AI features and sync
last month.

## Where Koru stands

Koru is a native WebKit browser for Mac. It can import from Arc in one step: each Space becomes
a profile, or you can get one profile per Arc profile with a folder for each Space. Pinned tabs
keep their nested folders, and open tabs, favorites, history, bookmarks, and sign-ins come
along. The import is only in the Nightly
channel for now (Settings › Updates, Apple silicon Macs). Press ⌘T and choose **Import from Arc**. macOS asks once for the "Arc Safe Storage"
Keychain key. Koru reads Arc's files and never changes them, and only you can start an import,
not an agent. The [full guide](/koru/journal/leaving-arc/) has the details.

What it doesn't do:

- It doesn't import passwords, and it can't fill from Apple Passwords or use passkeys yet. Move
  passwords to your password manager first. Koru runs Chrome extensions, and the 1Password and
  Bitwarden extensions are checked on every build, but the link to their desktop apps isn't
  supported yet.
- It doesn't import Easels or Boosts, and it has no sync.

Koru can't know what Arc does with its files on December 22, so import before then. It also
imports from Chrome, Safari, Dia, Brave, Edge, Vivaldi, Firefox, and Zen.

## What we don't know

We don't know what happens to Arc's local files after December 22, so we won't guess. Finish
every export and import before then, while Arc still works.

## What to do next

Open Arc now and run the Spaces export, then the password export for each profile.

## Sources

- [MacRumors: Arc Browser for Mac Will Stop Working on December 22](https://www.macrumors.com/2026/12/14/arc-browser-mac-will-stop-working-december-22/)
- [Arc Help Center: How do I export my pinned and favorite tabs in Arc to another browser](https://resources.arc.net/hc/en-us/articles/25583851606039-How-Do-I-Export-my-Pinned-and-Favorite-Tabs-in-Arc-to-Another-Browser)
- [Arc Help Center: How do I find my saved passwords in Arc for desktop](https://resources.arc.net/hc/en-us/articles/25619249733783-How-Do-I-Find-My-Saved-Passwords-in-Arc-for-Desktop)
- [9to5Mac: Firefox makes it easier to switch from Arc before next week's shutdown](https://9to5mac.com/2026/12/14/firefox-makes-it-easier-to-switch-from-arc-before-next-weeks-shutdown/)
- [Google Chrome Help: Import or export passwords with Chrome](https://support.google.com/chrome/answer/13068232)
