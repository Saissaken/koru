---
title: "Tabs that sleep: how Koru frees memory, and when"
description: "What tab hibernation is, when Koru puts a tab to sleep, what happens when you come back, and where it falls short."
date: 2026-12-23
author: The Koru team
tags: [timely, tabs, memory, performance, mac]
draft: false
faq:
  - q: "What is a sleeping tab?"
    a: "It is a tab that keeps its place, title and history but has released its live page to free memory. In Koru it looks dimmed in the sidebar and reloads when you come back."
  - q: "When does Koru put a tab to sleep?"
    a: "By default after 15 minutes unused. It can happen sooner with more than 30 awake tabs in a profile, when macOS reports low memory, or when a background tab keeps the processor busy."
  - q: "Will I lose text I typed into a form?"
    a: "A tab with text you typed and haven't sent stays awake. A page that keeps other state only in memory loses it when it reloads."
  - q: "Can I turn tab sleeping off?"
    a: "Yes. Choose Never in Settings › Performance. Sleep Tab and Sleep Other Tabs still work when you run them yourself."
---

A sleeping tab keeps its place, title and history, but lets go of its live page to free memory. By default, Koru puts a tab to sleep after 15 minutes unused, and dims it in the sidebar. When you come back, the page reloads, usually with a static copy on screen while it does.

## When a tab goes to sleep

- **Idle time.** The default is 15 minutes unused.
- **Too many awake tabs.** A profile keeps at most 30 tabs awake. Past that, the least recently used sleep first.
- **Low memory.** When macOS reports low memory, tabs unused for a minute sleep right away. When it is critical, tabs off screen sleep without waiting.
- **A busy background tab.** If a tab keeps more than half a processor core busy for 30 seconds, Koru shows a notice naming it. If it keeps going for 2 more minutes, it goes to sleep and a second notice says so.

## What stays awake

Automatic sleep spares tabs that are playing media or using the camera, microphone, or screen. A tab with text you typed and haven't sent, such as a half-written reply, stays awake too. So does a background tab whose dialog is waiting for your answer. The rule for busy tabs also leaves alone tabs on screen and tabs that agents work in.

## What happens when it wakes

When a tab goes to sleep, Koru saves a static copy of the whole page as a PDF in the caches folder. Open the tab and the copy appears at once, where you had scrolled, while the page reloads behind it. You can scroll the copy. A click, or any key that doesn't scroll, switches to the live page, and so does `tabs.showLivePage` (Show Live Page in ⌘T).

There is no copy in a private window, when the tab slept because the Mac was short of memory, or when the copy would be over 25 MB. The copy is deleted once the live page shows, when the tab closes, and at the next launch.

Some sites, Microsoft 365 among them, keep your sign-in in the tab's `sessionStorage`. Koru holds that in memory while the tab sleeps, never on disk, and puts it back when the same site loads again.

## How to do it yourself

- **Sleep Tab** (`tabs.sleep`): press ⌘T and type it, or right-click a tab.
- **Sleep Other Tabs** (`tabs.sleepOthers`): sleeps the other tabs in the profile. Tabs on screen, playing media, using the camera or microphone, holding typed text, or used by an agent stay awake.
- **Task Manager** (`tabs.taskManager`): lists each tab's memory and processor use, heaviest first. Select tabs and press **Sleep**.
- **Settings › Performance** (`settings.hibernation`): choose 5, 15, 30, or 60 minutes, or Never. Never turns automatic sleep off, including the low memory, 30 tab, and busy tab rules.

## How much memory it frees

We have one measurement to share, from one CI run on December 22, 2026, on a virtual Mac with 20 tabs of our own test pages. WebKit's page processes used 1,614 MB of resident memory with 20 tabs loaded, and 95 MB after 19 slept.

Read it with care. It is one run. Resident memory counts shared libraries once in every process that uses them, so the totals read high. The pages are test pages, not real sites. The app's own process barely changes, from 152 MB to 144 MB.

## How other browsers do it

Chrome's [Memory Saver](https://support.google.com/chrome/answer/12929150) deactivates tabs you aren't using and reloads them when you open them. It has three levels: Moderate, Balanced (recommended), and Maximum. Audio or video, screen sharing, page notifications, active downloads, partly filled forms, pinned tabs, and connected USB or Bluetooth devices keep a tab from being deactivated. You can also list sites to always keep active.

Firefox [unloads tabs](https://support.mozilla.org/en-US/kb/unload-inactive-tabs-save-system-memory-firefox) when system memory is low, starting with the least recently used. Its [tab unloader](https://firefox-source-docs.mozilla.org/browser/tabunloader/) skips tabs playing media, in Picture-in-Picture, or using WebRTC, and is less likely to unload pinned tabs. The `about:unloads` page lists tabs and has an Unload button.

## Where it falls short

- Waking a tab costs a reload, and that needs the network.
- The copy is a picture-like PDF, not a live page.
- A page that keeps state only in memory loses it on reload.
- A background tab with work to do while you're away stops doing it once asleep.
- Koru has no per-site "never sleep" list. Chrome has one.

Everything described here is in both Stable (Koru 331) and Nightly.

## Sources

- Koru docs: [tabs and hibernation](https://github.com/Saissaken/koru/blob/main/docs/features/tabs-and-hibernation.md), [sleep tabs](https://github.com/Saissaken/koru/blob/main/docs/features/sleep-tabs.md), [busy tabs](https://github.com/Saissaken/koru/blob/main/docs/features/cpu-hungry-tabs.md), [Task Manager](https://github.com/Saissaken/koru/blob/main/docs/features/task-manager.md), and [performance](https://github.com/Saissaken/koru/blob/main/docs/PERFORMANCE.md)
- Google: [Memory Saver in Chrome](https://support.google.com/chrome/answer/12929150)
- Mozilla: [unload inactive tabs](https://support.mozilla.org/en-US/kb/unload-inactive-tabs-save-system-memory-firefox) and [tab unloader](https://firefox-source-docs.mozilla.org/browser/tabunloader/)

## Next

Press ⌘T, type "Task Manager", and see which tabs use the most memory.
