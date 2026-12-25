---
title: "Koru vs Chrome: an honest comparison"
description: How Koru, a native WebKit browser for Mac, compares with Google Chrome on engine, platforms, extensions, video, passwords, privacy, AI and agents.
date: 2026-12-16
updated: 2026-12-25
author: The Koru team
tags: [comparison, chrome, chromium, mac, browsers]
draft: false
compare: chrome
faq:
  - q: "Why use Koru instead of Chrome on a Mac?"
    a: "Koru is a native Mac app on WebKit, the engine that ships with macOS, with no account and no telemetry. Every action is a command that you, the koru command line and AI agents over MCP all share. Chrome is ahead on extensions, platforms, sync and maturity."
  - q: "Does Koru run Chrome extensions?"
    a: "Yes, many of them. Koru installs extensions from the Chrome Web Store and runs them through WebKit's web extension API. Extensions from the store update by themselves. Unlocking a password manager through its Mac app is not supported. Koru also has its own ad and tracker blocker, cookie banner rejection and dark pages."
  - q: "Does Chrome send data to Google by default?"
    a: "Google says Chrome sends usage statistics and crash reports by default, and that you can turn this off in Settings, under You and Google, Google services. Koru has no telemetry; crash reports stay on your Mac unless you choose to send one."
  - q: "Can sites that only work in Chrome work in Koru?"
    a: "Often. Koru can present as the latest Chrome, everywhere or on one site. Only the name changes; the engine is still WebKit, so a site that needs a Chrome-only feature still won't work."
  - q: "Is Koru faster than Chrome?"
    a: "Not on page speed. On December 20, 2026, Chrome scored more than twice Koru's Speedometer 3.1 result and was ahead on JetStream 3 and launch time. Koru scored higher on MotionMark 1.3 and used less memory and energy with 40 tabs open."
---

Chrome is the most used browser in the world, and it runs almost everywhere. Koru is a small,
open-source browser made only for the Mac, written in Swift on WebKit, the engine that ships with
macOS. Chrome wins on extensions, platforms, sync and maturity. Koru is for people on a Mac who
want a native app with no account and no telemetry, where every action is a command that agents
and scripts can run too.

## The short verdict

**Choose Koru if** you use a Mac, want a native WebKit browser with no account and no telemetry,
want tabs in a sidebar and a command bar for everything, or want AI agents to work in your
browser without touching your tabs.

**Choose Chrome if** you rely on extensions that talk to a Mac app, use Windows, Linux, Android or
ChromeOS too,
want Google's sync for passwords and passkeys, or need a browser with years of polish today.

## At a glance

| | Koru | Chrome |
|---|---|---|
| Engine | WebKit, the system engine of macOS | Blink (Chromium) |
| Platforms | Mac (macOS 15.4 or later) | Windows, macOS, Linux, ChromeOS, Android, iOS |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit, with automatic updates | Chrome Web Store (Manifest V3) |
| DRM video | FairPlay through WebKit; Netflix often fails | Netflix on Mac up to Full HD |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Google Password Manager, passkeys synced across Chrome devices |
| Telemetry | None | Usage statistics and crash reports on by default; can be turned off |
| AI and agents | Optional, on-device with Apple Intelligence; Claude, Codex and ChatGPT connect over MCP | Gemini in Chrome; auto browse in preview for some paid US plans |
| Price and source | Free, open source (Apache 2.0) | Free, proprietary; built mostly from open-source Chromium |
| Status | Early, new builds most days | Mature, the most used browser |

## Where Koru is ahead

**Native to the Mac.** Koru is written in Swift with AppKit and SwiftUI, and uses the WebKit that
ships with macOS. Engine updates and security fixes arrive with macOS updates. On macOS 26 and
later it uses Liquid Glass like the rest of the system.

**No account, no telemetry.** Koru never asks you to sign in, and it sends no usage statistics.
Crash reports stay on your Mac: ⌘T **Report a Crash** opens a GitHub issue for you to read and
send yourself. By itself, Koru connects only to GitHub for updates, to the ad blocker's filter
list site when the blocker is on, to your
search engine when you search, and to the sites you visit for
their icons. The [full list](https://github.com/Saissaken/koru/blob/main/docs/PRIVACY.md) is public. Google says Chrome
sends usage statistics and crash reports by default, and lets you turn that off.

**Blocking built in.** Koru blocks ads and trackers with EasyList and EasyPrivacy, applied by
WebKit before a request is made, and rejects cookie banners. Both are optional and can be turned
off per site. Chrome extensions can block ads too, though critics say Manifest V3 limits the
rules ad blockers can use.

**On-device AI, only when asked.** On macOS 26 with Apple Intelligence, ⌘T can summarize or
translate a page and answer questions about it. Apple's model does the work on your Mac, and you
can turn it off.

**Your agent, kept apart.** Claude, Claude Code and Codex connect from
Settings, and ChatGPT through a temporary tunnel. Agents run the same commands you do, minus a
few kept for you alone, in their own background tabs, so your tab never changes under you. You can watch it, pause it, and
give it a profile of its own so it never sees your sign-ins. Agents never see what a password
field holds.

**The page is the app.** Tabs in a sidebar you can hide, no toolbar, no title bar, and a ⌘T
command bar that opens addresses, finds tabs and history, and runs every command.

## Where Chrome is ahead

Chrome is mature and everywhere, and it does a lot Koru can't yet.

- **Extensions.** Both install from the Chrome Web Store, but Chrome runs every extension as its
  authors test it. Koru runs them through WebKit, so some don't work, and none can talk to a
  password manager's Mac app.
- **Everywhere.** Chrome runs on Windows, macOS, Linux, ChromeOS, Android and iOS. Koru runs only
  on the Mac.
- **Passwords, passkeys and sync.** Google Password Manager saves passwords and passkeys and syncs
  them across Chrome devices. Koru can't fill from Apple Passwords or use passkeys until the
  project has an Apple Developer ID, and has no sync.
- **Video.** Netflix lists Chrome on Mac with up to Full HD. In Koru, Netflix often fails.
- **Site compatibility.** Sites built only for Chrome just work. Koru can present as Chrome, but
  its engine is still WebKit.
- **Maturity.** Chrome has years of releases behind it. Koru builds are signed ad hoc, so macOS warns the first time
  you open a downloaded copy. Homebrew skips that step.

## Benchmarks

Measured on December 20, 2026, in one run on a GitHub Actions Mac (Apple M1, virtual), with
each browser in a fresh profile. Higher is better for the three suites; lower is better for
launch, memory and energy.

| Test | Koru | Chrome |
| --- | --- | --- |
| Speedometer 3.1 | 8.1 | **18.8** |
| JetStream 3 | 119.2 | **197.6** |
| MotionMark 1.3 | **3942** | 2288 |
| Launch | 4,577 ms | **3,219 ms** |
| Memory, 40 tabs | **3,981 MB** | 6,510 MB |
| Energy impact, 40 idle tabs | **57.9** | 158.8 |

Chrome is much faster on Speedometer, the suite closest to using web apps, and on JetStream,
and it starts sooner. Koru draws graphics faster on MotionMark, uses about 40% less memory with
40 tabs open and much less energy while they sit idle. Closing the Speedometer gap is Koru's top
performance work. One run on a cloud Mac is a first look, not a verdict. The [benchmarks page](/koru/docs/browser-benchmarks/) has every browser we test, the method, and a new run every week.

## Sources

- [Wikipedia: Google Chrome](https://en.wikipedia.org/wiki/Google_Chrome)
- [Google Chrome Help: How Chrome keeps your usage statistics and crash reports private](https://support.google.com/chrome/answer/14746339)
- [Chrome for Developers: Passkeys in Google Password Manager on desktop](https://developer.chrome.com/blog/passkeys-gpm-desktop)
- [Google: The new era of browsing, putting Gemini to work in Chrome](https://blog.google/products-and-platforms/products/chrome/gemini-3-auto-browse/)
- [Netflix Help: Supported browsers and system requirements](https://help.netflix.com/en/node/30081)
