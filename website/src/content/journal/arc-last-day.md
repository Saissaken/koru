---
title: "Arc's last day: what it got right, and what to do now"
description: Arc shuts down today, December 22, 2026. What to do if you missed the export, which Arc ideas live on in Koru, and where Koru is not the right choice.
date: 2026-12-22
author: The Koru team
tags: [news, timely, arc, migration]
draft: false
faq:
  - q: What should I do if I missed Arc's export?
    a: Don't delete Arc or its data folder. If Arc still opens, try the export. If it doesn't, back up the folder and use a browser that can read Arc's files from disk.
  - q: Will Arc's export still work after the shutdown?
    a: We don't know. Arc says to export before December 22 and gives no hour for the shutdown. If Arc still opens for you, try it now.
  - q: Can Koru import from Arc if Arc no longer opens?
    a: Koru's import reads only Arc's files on disk, so Arc doesn't need to run. The files have to be there, and we haven't tested an import after the shutdown. The import is in the Nightly channel only, for Apple silicon Macs.
  - q: Does Arc Search on iPhone stop working too?
    a: No. Arc says Arc Search for iPhone keeps working as a browser, without sign-in, tab sync, or AI features. On Android, Arc Search leaves the Play Store today.
---

Arc for macOS and Windows [stops working today](https://arc.net/), December 22, 2026. If you missed the export, don't delete Arc or its data folder: try the export if Arc still opens, and otherwise use a browser that reads Arc's files from disk.

## What happens today

Arc accounts are deactivated, and personal data tied to them is deleted within 30 days, according to [Arc's notice](https://arc.net/) and [MacRumors](https://www.macrumors.com/2026/12/22/arc-browser-shuts-down-today/). Browsing history and passwords are [stored on your computer](https://www.notebookcheck.net/Arc-Browser-shuts-down-today-What-happens-to-your-tabs-and-passwords.1486090.0.html), separate from that account data.

We don't know what hour Arc stops, whether the export still works once it does, or what Arc does with its files on your Mac.

## What if you missed the export?

**First, try it anyway.** If Arc still opens, go to **Arc > Settings > Advanced > Export Data**. It saves your tabs as a list of links. Our [export checklist](/koru/journal/arc-export-checklist/) covers what else to save and what each export leaves out.

**Then copy Arc's data folder**, whether or not the export worked:

1. Quit Arc.
2. In Finder, choose **Go > Go to Folder**.
3. Enter `~/Library/Application Support/Arc`.
4. Copy that folder somewhere safe.

The copy holds private data, including history, cookies, and saved passwords in encrypted form, so keep it to yourself. Passwords and cookies are encrypted with a key in your login Keychain called "Arc Safe Storage". Don't delete that item. The copied folder alone is not enough to read them on another Mac.

Your sidebar lives in a file there called `StorableSidebar.json`. [Notebookcheck](https://www.notebookcheck.net/Arc-Browser-shuts-down-today-What-happens-to-your-tabs-and-passwords.1486090.0.html) mentions an open-source script, arc-export, that turns pinned tabs from that file into HTML bookmarks. Neither they nor we have checked that it works after the shutdown.

## Thank you, Arc

Arc made a good case that tabs belong in a sidebar. A line that separates what you keep from what you're only visiting is a clear idea. So is letting old tabs put themselves away.

Koru took those ideas, and a few more: a grid of favorites, split view, and links from an app opening in a chosen profile. We're grateful for the work.

## Where Koru fits

Koru is an open-source WebKit browser for Mac. It has a sidebar, pinned tabs above a line, favorites, split view, and tabs that archive after 12 hours. Pinned tabs, folders, the archive, and choosing a profile for an app's links are in Nightly for now.

Its Arc import reads Arc's files on disk, so Arc doesn't need to run or open. It brings spaces, pinned tabs, nested folders, open tabs, favorites, history, bookmarks, and sign-ins. The [import guide](/koru/journal/leaving-arc/) explains how they map to Koru. If the sidebar file is gone, history, bookmarks, and sign-ins still come over.

**The import is only in Nightly.** The current stable build, Koru 25, which the download page and Homebrew give you, doesn't have it. Nightly needs an Apple silicon Mac with macOS 15.4 or later.

1. [Install Koru](/koru/docs/install/).
2. Open **Settings › Updates**, choose **Nightly**, and let Koru update and restart.
3. Press ⌘T and choose **Import from Arc**.

macOS asks once whether Koru may use the Keychain key. Our automated tests haven't covered that prompt against a real Arc, and we haven't tested an import after the shutdown.

## Where Koru doesn't fit

- It doesn't import passwords, Easels, Boosts, or extensions.
- It has no sync, no passkeys, and no Apple Passwords.
- It runs on Macs only, so not on Windows or your phone.
- Many Chrome extensions work, but native messaging, the link to a desktop app, doesn't.
- Downloads are signed ad hoc, so macOS warns you the first time you open one.

If one of those matters to you, see our [honest list of Arc alternatives](/koru/journal/arc-alternatives-mac/). Dia, from the same team as Arc, is [the path its makers offer](https://arc.net/).

## What to do next

Quit Arc and copy its data folder before you change anything else.

## Sources

- [Arc: shutdown notice](https://arc.net/)
- [MacRumors: Arc browser shuts down today](https://www.macrumors.com/2026/12/22/arc-browser-shuts-down-today/)
- [Notebookcheck: Arc Browser shuts down today, what happens to your tabs and passwords](https://www.notebookcheck.net/Arc-Browser-shuts-down-today-What-happens-to-your-tabs-and-passwords.1486090.0.html)
