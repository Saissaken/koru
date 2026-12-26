---
title: Split view in one keystroke
description: 'How to see two tabs side by side on a Mac with Koru: the keys, up to four tabs, Open Link Beside, Sync Scrolling, and the limits.'
date: 2026-12-26
author: The Koru team
tags: [tip, split-view, keyboard, mac]
draft: false
faq:
  - q: 'How do I see two tabs side by side on a Mac in Koru?'
    a: 'Press ⌘\ and the current tab opens beside the tab you used last. Press ⌥⌘\ to go back to one tab.'
  - q: 'How many tabs can a split hold?'
    a: 'From two to four, each in its own rounded card.'
  - q: 'Is a split saved?'
    a: 'Yes. The split is saved with the tabs of your profile.'
---

Koru, an open-source browser for Mac, shows two tabs side by side. Press ⌘\ and the current tab opens beside the tab you used last. Press ⌥⌘\ to go back to one tab.

## Which keys work a split?

| Keys | What they do |
|---|---|
| ⌘\ | Open a split with the tab used last |
| ⌥⌘\ | Go back to one tab |
| ⌃⌘\ | Focus the next card |
| ⌃⌥⌘← or ⌃⌥⌘→ | Move the gap beside the focused card by 5% |

You can also press ⌘T and type "Split View". Selecting a tab outside the split shows it alone. Select one of the split's tabs and the split comes back.

## How to add a third or fourth tab

Drag a tab from the sidebar to the left or right edge of a card, or to a gap between cards. A tinted area shows where it will go. You can also ⌥-click a tab in the sidebar, or press ⌘T and choose "Add to Split View" (`split.add`).

## How to even out the widths

Double-click a gap between cards, and every card gets the same width. Running `split.resize` without a place does the same.

## How to open a link beside the page

Right-click a link and choose **Open Link Beside**. The link opens in a new tab right next to the page you clicked in. It joins the split on screen, or starts a new split of the two. This works for http and https links.

## How to scroll pages together

Press ⌘T and run "Sync Scrolling in Split View" (`split.syncScroll`). When you scroll one page, the others scroll to the same fraction of their height. One use is to read two versions of a long document side by side. Run it again to stop. The setting is saved with that split, and a new split starts without it.

## Where it falls short

- A split holds four tabs at most. With four on screen, Open Link Beside says the split is full.
- Tabs on screen in a split don't [go to sleep on their own](/koru/journal/tabs-that-sleep/), so they keep using memory.
- Sync Scrolling matches the fraction of each page's height, not its content. Pages with different layouts may not line up.
- AI agents connected to Koru can't open or change a split. Those commands are for you only.

## Next

Open a page you want to compare, then another, and press ⌘\\. The full list of split commands is in [split.md](https://github.com/Saissaken/koru/blob/main/docs/commands/split.md).
