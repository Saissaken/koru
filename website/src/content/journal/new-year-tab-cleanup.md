---
title: A New Year tab cleanup
description: 'How to clean up too many tabs on a Mac with Koru: keep what matters, close duplicates, then sleep or close the rest, in a safe order.'
date: 2027-01-02
author: The Koru team
tags: [tip, tabs, mac]
draft: false
faq:
  - q: 'How do I close duplicate tabs on a Mac in Koru?'
    a: 'Press ⌘T and run Close Duplicate Tabs. It keeps one tab of each page, and ⌘Z brings the others back.'
  - q: 'How do I close all my tabs except the important ones?'
    a: 'Pin or favorite the ones you want to keep, then press ⌘T and run Clean Up Tabs. It closes the tabs below the line in the sidebar and spares pinned tabs, favorites, and tabs agents work in.'
  - q: 'Does Koru close old tabs by itself?'
    a: 'Yes. A tab unused for 12 hours moves to the Archive. Settings › Performance changes that to a day, a week, or never.'
---

To clean up too many tabs on a Mac, first save the ones you need, then close the duplicates, and only then sleep or close the rest. In Koru, an open-source browser for Mac, the main cleanup actions are commands you can run after pressing ⌘T.

## What order is safe?

1. **Keep first.** Press ⌘D to add the current site to your favorites, which hold up to 12 sites per profile. Use Pin Tab (`tabs.pin`) for other pages you want to stay. Pinned tabs sit above the line at the top of the sidebar.
2. **Run Close Duplicate Tabs** (`tabs.closeDuplicates`). It keeps one tab of each page: the current one, else a pinned one, else the one used last. It never closes pinned tabs or tabs agents work in.
3. **Pick several.** ⌘-click tabs one by one, or ⇧-click to take a range. The tab on screen counts too. Right-click one of them to close them all or move them to a folder.
4. **Then choose how far to go.**
   - Sleep Other Tabs (`tabs.sleepOthers`) keeps tabs in the list and releases their pages. Tabs on screen, playing media, using the camera or microphone, holding text you typed, or used by an agent stay awake.
   - Clean Up Tabs (`tabs.cleanUp`) closes every tab below the line, including the one on screen. Pinned tabs, favorites, and tabs agents work in stay.

Steps 2 to 4 each close their tabs at once, so one ⌘Z brings them all back. For what a sleeping tab keeps, see [tabs that sleep](/koru/journal/tabs-that-sleep/).

## How does it stay tidy?

A tab you haven't used for 12 hours closes into the Archive at the bottom of the sidebar. Tabs on screen, pinned tabs, favorites, tabs playing sound, and tabs an agent is working in are spared. Settings › Performance changes the wait to a day, a week, or never. Koru keeps archived tabs for 30 days, at most 500 per profile, one entry per page. Private windows never archive.

## Where it falls short

- ⌘Z brings back a cleanup of any size, but only until you quit. After that, Koru remembers the last 25 closed tabs per profile. ⇧⌘T reopens them one at a time.
- Links that a page opens in a new tab still open a new tab, even if you have that page open.
- Favorites stop at 12.
- A sleeping tab reloads when you open it.
- Clean Up Tabs doesn't spare what Sleep Other Tabs does. It closes tabs in folders below the line, and tabs with text you typed and haven't sent.

## Next

Pin the tabs you can't lose, then press ⌘T and type "Close Duplicate Tabs". Everything here is in both Stable (Koru 331) and Nightly. The details are in [pinned-tabs.md](https://github.com/Saissaken/koru/blob/main/docs/features/pinned-tabs.md).
