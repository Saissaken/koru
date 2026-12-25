---
title: "Koru vs Orion: an honest comparison"
description: Koru and Orion are both WebKit browsers on the Mac. How they differ on extensions, sync, privacy, price, source code, agents and platforms.
date: 2026-12-25
author: The Koru team
tags: [compare, comparison, orion, webkit, mac, browsers]
draft: false
compare: orion
faq:
  - q: "What is the main difference between Koru and Orion?"
    a: "Both are free WebKit browsers. Orion, by Kagi, is the more mature one: it runs on Mac, iPhone, and iPad, syncs between them, and takes extensions from three sources. Koru is a young, Mac-only, open-source browser where every action is a command that scripts and AI agents can run."
  - q: "Which Mac browsers are native apps built on WebKit, other than Safari?"
    a: "Orion and Koru are two examples. Kagi calls Orion 100% native on macOS, and Koru is written in Swift. Orion ships its own copy of WebKit, and Koru uses the WebKit that comes with macOS."
  - q: "Is Orion or Koru free?"
    a: "Both are free. Orion has an optional Orion+ plan at $5 a month, $50 a year, or $150 for life. Koru has no paid tier and is open source under Apache 2.0."
  - q: "Do Orion and Koru run Chrome and Firefox extensions?"
    a: "Orion installs from the Chrome Web Store and Firefox Add-ons, and loads Safari web extensions from disk. Kagi still calls its extension support beta. Koru runs Chrome extensions, not Firefox ones."
  - q: "Can I move from Orion to Koru?"
    a: "Yes. Press ⌘T and run Import from Another Browser. Koru brings the history, bookmarks, Reading List, and sign-ins of Orion's default profile."
---

Koru and Orion are both free browsers for the Mac built on WebKit. Orion, by Kagi, is further
along: it has sync, iPhone and iPad apps, and extensions from more places. Koru is younger, fully
open source, and built so that the keyboard, scripts, and AI agents can run every action.

## The short verdict

**Choose Orion if** you want one browser on Mac, iPhone, and iPad, need Firefox extensions, run a
Mac older than macOS 15.4, or want a browser with more history behind it.

**Choose Koru if** you use a Mac with macOS 15.4 or later and want split view, a `koru` command
line, AI agents over MCP, on-device summaries, and source code you can read.

## At a glance

| | Koru | Orion |
|---|---|---|
| Engine | WebKit, the copy that comes with macOS | WebKit, its own copy |
| Platforms | Mac (macOS 15.4 or later) | macOS 10.14 through 27, iPhone, iPad |
| Extensions | Chrome Web Store | Chrome Web Store, Firefox Add-ons, Safari (from disk) |
| Sync | None | Tabs, bookmarks, Reading List, and passwords |
| Passwords | No Apple Passwords or passkeys yet | Saved in the Mac's Keychain |
| Telemetry | None | Kagi says none built in |
| AI | On-device, with Apple Intelligence, when asked | No built-in AI code in its core |
| Price | Free, no paid tier | Free, with optional Orion+ |
| Source | Open (Apache 2.0) | Some components open, more intended |

## Where Koru is ahead

**Commands for people, scripts, and agents.** Every Koru action is a command. The ⌘T bar, menus,
shortcuts, the `koru` command line, and MCP run the same list. Agents see only their own tabs and
the tabs you share, and can have a profile of their own. Orion's docs describe an
[`orion://` URL scheme](https://help.kagi.com/orion/misc/technical.html) for opening pages and
searching. We found no command line tool or MCP server in the docs we read.

**Split view.** Koru shows two to four tabs side by side. In Orion this is a
[long-running request](https://orionfeedback.org/d/80-side-by-side-tabs-split-view/104), and we
did not find it in the release notes we read.

**On-device AI.** On macOS 26 with Apple Intelligence, Koru can summarize, translate, and answer
questions about a page on your Mac. It runs only when you ask, and you can turn it off. Orion
[chose to keep AI code out of its core](https://blog.kagi.com/orion). Its
[Summarize Page item](https://help.kagi.com/orion/features/summarize-page.html) uses Kagi's
service and needs a Kagi subscription. If you want no AI at all, that is a point for Orion.

**Open source today.** All of Koru is under Apache 2.0. Kagi's
[FAQ](https://help.kagi.com/orion/faq/faq.html) says it has started with some of Orion's
components and intends to open more.

## Where Orion is ahead

Orion is a good browser, and on many everyday things it is well ahead of Koru.

- **Extensions.** Orion takes them from the
  [Chrome Web Store, Firefox Add-ons, and Safari](https://help.kagi.com/orion/browser-extensions/macos-extensions.html).
  Kagi is candid about the limits: support is beta, covers about 70% of the WebExtensions APIs,
  and many extensions are not fully supported. Koru runs Chrome extensions only. Nine are tested
  on every Mac build, and none can unlock a password manager through its Mac app.
- **Sync.** Orion [syncs tabs, bookmarks, and the reading list](https://help.kagi.com/orion/features/syncing-data.html)
  across Mac, iPhone, and iPad, and [Kagi says](https://orionbrowser.com/platforms/macos)
  passwords sync too. Koru has no sync.
- **iPhone and iPad.** Orion has apps for both. Koru has no phone or tablet app.
- **Passwords.** Orion keeps passwords in the Mac's Keychain. Koru can't use Apple Passwords or
  passkeys; that needs an Apple Developer ID and Apple's approval.
- **Older Macs.** Orion [has downloads from macOS 10.14 to 27](https://orionbrowser.com/platforms/macos).
  Koru needs 15.4.
- **Its own newer WebKit.** Orion can update its engine on its own schedule. It
  [moved to the Safari 27.2 engine](https://orionbrowser.com/updates/orion-rc-release-notes.html)
  in a November release candidate, and 1.1.6, from December 22, 2026, includes
  [11 WebKit security fixes from Safari 27.3](https://releasebot.io/updates/orion/orion-browser).
  Koru gets engine fixes when macOS updates.
- **More on the page and in the sidebar.** Vertical tree tabs, tab groups, Focus Mode, link
  previews, programmable buttons, and translation on macOS 26 and later.
- **Maturity.** Koru is early. Its builds are not notarized, so macOS warns you the first time
  you open one, and Netflix often fails.

Both browsers have profiles and containers. Orion's
[profiles](https://help.kagi.com/orion/features/profiles.html) are isolated down to passwords and
extensions, and appear as separate apps in the Dock. Koru's share one window, switch with ⌃1 to
⌃9, and each can have its own proxy.

## Privacy

Orion's [FAQ](https://help.kagi.com/orion/faq/faq.html) says it has no built-in telemetry, and
that it blocks first-party and third-party ads and trackers by default.

Koru has no telemetry and no server of its own. Its ad blocker (EasyList and EasyPrivacy), cookie
banner rejection, and dark pages are on by default. It does contact some hosts by itself, such as
GitHub for updates and the sites you visit for their icons. The
[full list](https://github.com/saissaken/koru/blob/main/docs/PRIVACY.md) is public, and you can
check it with a network monitor. We have not monitored Orion's traffic ourselves.

## Benchmarks

We can't say which is faster. Our weekly run on December 20, 2026 tried Orion 1.1.4, but it did
not open within 60 seconds on our cloud Mac, so we have no Orion numbers. That is about our test
setup and is not evidence against Orion.

For context on Koru itself: it scored well below Safari on Speedometer 3.1 that day, 8.1 against
18.4. The [benchmarks page](/koru/docs/browser-benchmarks/) has the method and each weekly run.

## How to try both

Orion is on [Kagi's download page](https://orionbrowser.com/platforms/macos). Koru installs with
Homebrew, or see the [install guide](/koru/docs/install/):

```sh
brew tap saissaken/koru https://github.com/Saissaken/koru
brew install --cask koru
```

To bring your Orion data over, press ⌘T, run **Import from Another Browser**, and choose
Orion. Koru imports the history, bookmarks, Reading List, and sign-ins of Orion's default
profile. Your Orion files are not changed, so you can keep using both.

## Sources

- [Orion for macOS](https://orionbrowser.com/platforms/macos)
- [Orion release candidate notes](https://orionbrowser.com/updates/orion-rc-release-notes.html)
- [Releasebot: Orion releases](https://releasebot.io/updates/orion/orion-browser)
- [Orion FAQ](https://help.kagi.com/orion/faq/faq.html)
- [Orion+](https://help.kagi.com/orion/orion-plus/orion-plus.html)
- [Extensions on macOS](https://help.kagi.com/orion/browser-extensions/macos-extensions.html)
- [Syncing data](https://help.kagi.com/orion/features/syncing-data.html)
- [Profiles](https://help.kagi.com/orion/features/profiles.html)
- [Summarize Page](https://help.kagi.com/orion/features/summarize-page.html)
- [Orion technical information](https://help.kagi.com/orion/misc/technical.html)
- [Kagi blog: Orion 1.0](https://blog.kagi.com/orion)
- [Orion feedback: split view](https://orionfeedback.org/d/80-side-by-side-tabs-split-view/104)
