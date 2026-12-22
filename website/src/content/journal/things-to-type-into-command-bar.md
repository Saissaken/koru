---
title: "Ten things to type into ⌘T"
description: "Ten commands in Koru's command bar that people often miss, from reopening closed tabs to watching a page for a price drop."
date: 2026-12-19
author: The Koru team
tags: [tip, command-bar, keyboard, mac]
draft: false
faq:
  - q: "What is the command bar in Koru?"
    a: "It is the box that opens with ⌘T (or ⌘L on the current address). It searches your tabs, commands and history in one list, so you can switch tabs, run an action or visit a site from the same place."
  - q: "Do I need to remember command names?"
    a: "No. Initials match, so \"rct\" finds Reopen Closed Tab. Letters in order but apart match too, so \"gthb\" finds github.com. Typing a word like \"tab\" or \"dark\" shows the commands that contain it."
  - q: "Can scripts or AI agents run the same commands?"
    a: "Yes. Everything in ⌘T is a command, and the menus, keyboard shortcuts, the MCP server for AI agents and the `koru` command line all use the same list."
---

⌘T opens Koru's command bar. It searches your tabs, commands and history in one list, so you can switch tabs, run an action or go to a site without leaving the keyboard. Commands only appear once you type, which is why many of them go unnoticed.

Matching is forgiving. Initials work: "rct" finds Reopen Closed Tab. Letters in order but apart work too: "gthb" finds github.com. With nothing typed, ⌘T lists your other tabs, most recent first, then up to three pages you visit most, and the last three tabs you closed, marked "Closed". ⌘L opens the same bar on the current address.

## The ten

1. **"rct"** runs Reopen Closed Tab (`tabs.reopen`, also ⇧⌘T). "Recently Closed Tabs" (`tabs.recentlyClosed`) lists every closed tab Koru keeps: the last 25 per profile, with their Back history, kept across quits.
2. **"yt cats"** searches YouTube. "gh koru" searches GitHub. Built in: yt, gh, wiki, maps, amazon, reddit, imdb, ddg, mdn and npm. Type a site like "etsy.com" or "amazon" and press Tab to search that site. Koru learns a site's own search after you search there once, and uses it only after Tab.
3. **"watch price below 80"** or **"watch back in stock"** runs Watch This Page for Changes (`watch.add`). Koru checks the page in the background, every hour by default, and sends a macOS notification when the condition is met. Clear conditions like prices and stock are read by rules, with no AI. You can have at most 50 watches.
4. **"Hide an Element…"** (`page.hideElement`) lets you click a banner, popup or box. It stays hidden on that site from now on. ↑ picks the box around it, and Esc cancels.
5. **"Close Duplicate Tabs"** (`tabs.closeDuplicates`) closes tabs showing a page another tab already shows. ⌘Z brings them back.
6. **"Split View"** (`split.open`) puts the current tab beside the tab you used last. "Add to Split View" takes it up to four tabs.
7. **"Dark Mode for This Site"** (`darkPages.toggleForSite`, ⇧⌘D) draws one site dark, or as it is, from now on.
8. **"Always Open Site in Profile"** (`sites.setProfile`) makes a site and its subdomains open in a profile you choose, such as your work profile. This holds for links, typed addresses and other apps. A command with one required argument appears once per choice, like "Work — Switch to Profile".
9. **"Sleep Other Tabs"** (`tabs.sleepOthers`) puts every other tab to sleep now. It spares tabs on screen, tabs playing media, tabs holding text you typed, and tabs used by agents.
10. **A plain sentence**, like "close all YouTube tabs", brings up an Ask Koru row (`commandBar.ask`) that does it with Apple's on-device model. One safe command runs at once. Anything that closes, clears or deletes, or takes more than one step, shows a preview first: Return runs it, Esc goes back. It is free and private, and nothing leaves the Mac.

## One list for everything

Everything in ⌘T is a command. The menus, keyboard shortcuts, the MCP server for AI agents and the `koru` command line all use the same list. For example, `koru shortcuts.set command=tabs.copyLink key=cmd+opt+c` gives Copy Link a new key from Terminal.

## Where it falls short

- Ask Koru, and judging free-form watch conditions like "a new episode is out", need a Mac with Apple Intelligence: Apple silicon and macOS 26 or later. Elsewhere the Ask Koru row never appears.
- Watches only check while Koru is open.
- Learned site searches skip private windows.
- You have to know a command exists to type it. Typing a word like "tab" or "dark" and reading the list is the way to find them.

## Next

Press ⌘T and type "rct". The full list of commands is in [COMMANDS.md](https://github.com/Saissaken/koru/blob/main/docs/COMMANDS.md).
