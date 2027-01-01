---
title: "Koru vs Firefox on a Mac: an honest comparison"
description: Koru and Firefox on a Mac, compared on engine, extensions, privacy defaults, sync, AI agents, and one benchmark run. Where each one wins.
date: 2027-01-01
author: The Koru team
tags: [compare, comparison, firefox, mac, browsers]
draft: false
compare: firefox
faq:
  - q: "Is Koru or Firefox better on a Mac?"
    a: "Firefox is the better choice for most people: it has sync, its own engine, mature add-on support, and runs on older Macs and other platforms. Koru is a young Mac-only WebKit browser for people who want built-in ad blocking, no telemetry, and AI agents that can work in their own tabs."
  - q: "Does Firefox block ads by default?"
    a: "Not as a general ad blocker. Its default tracking protection blocks several kinds of trackers. Koru blocks ads and trackers with EasyList and EasyPrivacy by default."
  - q: "Does Koru have sync like Firefox?"
    a: "No, and sync is not planned. Koru can export a profile's tabs and favorites to a file and import it on another Mac. Sign-ins and cookies are not included."
  - q: "Can Koru run Firefox add-ons?"
    a: "No. Koru runs Chrome extensions, installed from the Chrome Web Store, a folder, a .zip, or a .crx."
  - q: "Can I move from Firefox to Koru?"
    a: "Yes. Press ⌘T and run Import from Another Browser. Each Firefox profile brings its history, bookmarks, and sign-ins."
---

For most people, Firefox is the safer pick on a Mac: it is mature, syncs across devices, and has
its own engine. Koru is a young, Mac-only browser built on WebKit. It is worth a try if you want
ad blocking on by default, no telemetry, and AI agents that work in their own tabs.

## The short verdict

**Choose Firefox if** you use more than one device, rely on add-ons or passkeys, have a Mac older
than macOS 15.4, or want a browser with a long record.

**Choose Koru if** you use macOS 15.4 or later and want built-in ad blocking, containers without
an add-on, split view with up to four tabs, and agent support inside the browser.

## At a glance

| | Koru | Firefox |
|---|---|---|
| Engine | WebKit, part of macOS | Gecko, Mozilla's own |
| Platforms | Mac, macOS 15.4 or later | Desktop and mobile; Mac from macOS 10.15 |
| Extensions | Chrome extensions | Firefox add-ons |
| Sync | None | Yes, with a Mozilla account |
| Telemetry | None | On until you turn it off |
| Ad blocker | On by default | Tracking protection, not a general ad blocker |
| Split view | Two to four tabs | Two tabs |
| AI | On-device, with Apple Intelligence, when asked | Optional, with one switch to block it |
| Price and source | Free, open source (Apache 2.0) | Free, open source (MPL 2.0) |

## Engine

Firefox uses Gecko, an engine independent of Apple's and Google's. That matters for the web, and
it is a good reason to choose Firefox. Koru uses WebKit.

Firefox also runs on more Macs. Version 162
[needs macOS 10.15 or later](https://www.firefox.com/en-US/firefox/162.0/system-requirements/),
on Intel or Apple silicon. Koru needs macOS 15.4.

For video, Netflix says [Firefox on Mac plays up to 1080p](https://help.netflix.com/en/node/30081),
while Safari reaches 2160p. In Koru, Netflix often fails. Firefox is the better choice here.

## Extensions

Firefox wins. Its add-on support is mature, and Mozilla
[keeps supporting blocking webRequest](https://blog.mozilla.org/en/firefox/firefox-manifest-v3-adblockers/),
the API that full ad blockers such as uBlock Origin use.

Koru runs Chrome extensions, Manifest V2 and V3, through WebKit. It does not run Firefox add-ons.
Extensions also can't talk to Mac apps, so you can't unlock a password manager through its app.
Sign in inside the extension instead.

## Privacy defaults

Firefox has good protection out of the box. Its
[Standard tracking protection](https://support.mozilla.org/en-US/kb/enhanced-tracking-protection-firefox-desktop)
blocks social media trackers, cross-site tracking cookies, fingerprinters, and cryptominers, with
Total Cookie Protection on. It blocks tracking content only in private windows unless you choose
Strict. It is not a general ad blocker by default.

Firefox also sends
[technical and interaction data and a daily usage ping](https://support.mozilla.org/en-US/kb/technical-and-interaction-data)
unless you turn each off. Mozilla says the technical and interaction data leaves out your browsing history and searches.
[By default](https://www.mozilla.org/en-US/privacy/firefox/), search suggestions go to your search
provider as you type, and New Tab shows sponsored content that you can turn off.

Koru sends no telemetry and has no account. Nothing is sent while you type in the command bar.
It blocks ads and trackers, rejects cookie banners, and removes tracking parameters from links.
It still contacts some hosts by itself, such as GitHub for updates and the sites you visit for
their icons. One point for Firefox: Koru's canvas and audio fingerprinting protection is off by
default, because it can break sites.

## AI

Both make it optional. Firefox's [Smart Window](https://support.mozilla.org/en-US/kb/smart-window)
has an assistant that needs a Mozilla account and sends requests through Mozilla's servers to the
model provider. Mozilla says neither stores the chats. If you want no AI, Firefox can
[block all its AI features with one switch](https://support.mozilla.org/en-US/kb/firefox-ai-controls).

Koru can summarize, translate, and answer questions about a page with Apple's on-device model, so
nothing leaves your Mac. It needs macOS 26 and a Mac with Apple Intelligence on, and you can turn
it off in Settings.

## Sync and passwords

This is the clearest difference.
[Firefox Sync](https://support.mozilla.org/en-US/kb/sync) covers open tabs, history, bookmarks,
passwords, addresses, payment methods, add-ons, and settings. It is end-to-end encrypted, needs a
Mozilla account, and works on desktop and mobile. Firefox has also used
[passkeys from iCloud Keychain since version 122](https://www.firefox.com/en-US/firefox/122.0/releasenotes/).

Koru has no sync, and none is planned. It doesn't support passkeys or Apple Passwords yet.

## Tabs, containers, and agents

Firefox offers [vertical tabs](https://support.mozilla.org/en-US/kb/use-sidebar-access-tools-and-vertical-tabs)
as an option, [tab groups](https://support.mozilla.org/en-US/kb/tab-groups), and a
[split view of two tabs](https://support.mozilla.org/en-US/kb/split-view-firefox). For separate
sign-ins, Mozilla makes the
[Multi-Account Containers](https://support.mozilla.org/en-US/kb/containers) extension.

Koru keeps tabs in a sidebar and shows two to four side by side. Containers are built in: press ⌘T
and run **Open in New Container**. Instead of tab groups it has folders, which can hold other
folders. Both browsers have profiles.
[Firefox's](https://blog.mozilla.org/en/firefox/profile-management/) also keep extensions and
themes apart. In Koru, an extension is installed once for every profile, with separate data in each.

For agents, Mozilla has an [MCP server for Firefox](https://github.com/mozilla/firefox-devtools-mcp).
It is a separate Node.js package that launches its own Firefox by default, and its README says to
use a dedicated profile, never your regular one. Koru has MCP built in. Claude, Claude Code, and
Codex connect from Settings. Agents see only the tabs they open and the ones you share. By default
they work in your active profile, so give them their own if you want your sign-ins out of reach.

## Benchmarks

These numbers come from one run on December 27, 2026, on a virtual Mac (GitHub Actions, Apple M1).
Treat them as a rough guide. MotionMark in particular varies a lot between runs on that machine.

| Test | Koru | Firefox 162.0 |
|---|---:|---:|
| Speedometer 3.1 (higher is better) | 8.9 | **13.1** |
| JetStream 3 (higher is better) | **120.0** | 77.7 |
| MotionMark 1.3.1 (higher is better) | **1265** | 93 |
| Launch (lower is better) | 4,444 ms | 4,453 ms |
| Memory, 40 tabs (lower is better) | **4,616 MB** | 5,817 MB |
| Energy impact, idle (lower is better) | **53.3** | 105.5 |

Firefox is well ahead on Speedometer, the test closest to using web apps. Launch time is about
the same. The [benchmarks page](/koru/docs/browser-benchmarks/) explains the method.

## Coming from Arc

Firefox 162, out December 8, 2026,
[imports Arc spaces and favorites as bookmarks](https://www.firefox.com/en-US/firefox/162.0/releasenotes/).

## How to try Koru

The current Stable release is Koru 331, from December 22, 2026. Install it with Homebrew:

```sh
brew tap saissaken/koru https://github.com/Saissaken/koru
brew install --cask koru
```

Koru builds are not notarized, so macOS may warn you when you open a downloaded copy.

To bring your data over, press ⌘T, run **Import from Another Browser**, and choose Firefox. Each
profile comes with its history, bookmarks, and sign-ins. Your Firefox files are not changed, so
you can keep using both.

## Sources

- [Firefox 162 release notes](https://www.firefox.com/en-US/firefox/162.0/releasenotes/): released
  December 8, 2026; it imports Arc spaces and favorites as bookmarks
- [Firefox terms of use and license](https://www.mozilla.org/en-US/about/legal/terms/firefox/)
- [Firefox 162 system requirements](https://www.firefox.com/en-US/firefox/162.0/system-requirements/)
- [Firefox Sync](https://support.mozilla.org/en-US/kb/sync)
- [Enhanced Tracking Protection](https://support.mozilla.org/en-US/kb/enhanced-tracking-protection-firefox-desktop)
- [Technical and interaction data](https://support.mozilla.org/en-US/kb/technical-and-interaction-data)
- [Firefox privacy notice](https://www.mozilla.org/en-US/privacy/firefox/)
- [Split View](https://support.mozilla.org/en-US/kb/split-view-firefox)
- [Sidebar and vertical tabs](https://support.mozilla.org/en-US/kb/use-sidebar-access-tools-and-vertical-tabs)
- [Tab groups](https://support.mozilla.org/en-US/kb/tab-groups)
- [Containers](https://support.mozilla.org/en-US/kb/containers)
- [Firefox DevTools MCP](https://github.com/mozilla/firefox-devtools-mcp)
- [Smart Window](https://support.mozilla.org/en-US/kb/smart-window)
- [Firefox profiles](https://blog.mozilla.org/en/firefox/profile-management/)
- [Firefox AI controls](https://support.mozilla.org/en-US/kb/firefox-ai-controls)
- [Netflix supported browsers](https://help.netflix.com/en/node/30081)
- [Firefox 122 release notes](https://www.firefox.com/en-US/firefox/122.0/releasenotes/)
- [Mozilla on Manifest V3 and ad blockers](https://blog.mozilla.org/en/firefox/firefox-manifest-v3-adblockers/)
