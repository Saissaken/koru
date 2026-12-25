---
title: "Koru vs Zen: an honest comparison"
description: Koru and Zen are both open-source, sidebar-first browsers. How they differ on engine, platforms, extensions, DRM, sync, privacy and agents.
date: 2026-12-16
updated: 2026-12-25
author: The Koru team
tags: [comparison, zen, firefox, mac, browsers]
draft: false
compare: zen
faq:
  - q: "What is the main difference between Koru and Zen?"
    a: "The engine and the platform. Zen is a fork of Firefox and runs on Windows, macOS and Linux. Koru is a Mac-only app written in Swift on WebKit, the engine that ships with macOS. Both are free and open source, with tabs in a sidebar."
  - q: "Does Netflix work in Zen or Koru?"
    a: "Zen's FAQ says it lacks DRM support on Windows and macOS because it doesn't have a Widevine license yet, so Netflix, Spotify and similar services don't play. Koru uses Apple's FairPlay through WebKit; many services work, but Netflix often refuses WebKit browsers other than Safari."
  - q: "Does Koru support Firefox or Chrome extensions?"
    a: "Chrome extensions, yes: Koru installs them from the Chrome Web Store and runs them through WebKit's web extension API, and updates them daily. Firefox extensions, no. Zen runs Firefox extensions."
  - q: "Do Koru and Zen sync between computers?"
    a: "Zen syncs through Firefox Sync with a Mozilla account. Koru has no sync and none is planned; profiles move between Macs with export and import."
  - q: "Is Koru faster than Zen?"
    a: "On most of our tests, yes; on Speedometer, no. On December 20, 2026, Zen scored about 47% higher on Speedometer 3.1. Koru was ahead on JetStream 3, MotionMark 1.3 and launch time, and used about half the memory and energy with 40 tabs open."
---

Koru and Zen share a lot: both are free, open source and built around tabs in a sidebar. The main
difference is underneath. Zen is a fork of Firefox and runs on Windows, macOS and Linux. Koru is a
Mac-only app written in Swift on WebKit, the engine that ships with macOS. If you use more than
one operating system, Zen fits. If you live on a Mac and want a native app that agents and
scripts can drive, Koru fits.

## The short verdict

**Choose Koru if** you use a Mac only, want a native Swift and WebKit app that follows macOS, and
want every action available to the keyboard, scripts and AI agents.

**Choose Zen if** you need Windows or Linux too, rely on Firefox extensions, want sync between
computers, or want deep customization of the browser's look.

## At a glance

| | Koru | Zen |
|---|---|---|
| Engine | WebKit, the system engine of macOS | Firefox's engine (Gecko), as a fork of Firefox |
| Platforms | Mac (macOS 15.4 or later) | Windows, macOS and Linux; no mobile planned |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit | Firefox extensions |
| DRM video | FairPlay through WebKit; Netflix often fails | None on Windows and macOS yet (no Widevine license) |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Firefox's saved passwords, synced with a Mozilla account |
| Sync | None | Firefox Sync, with a Mozilla account |
| Telemetry | None | Says it collects none, and may have missed some of Firefox's |
| AI and agents | Optional, on-device with Apple Intelligence; Claude, Codex and ChatGPT connect over MCP | None we could confirm |
| Price and source | Free, open source (Apache 2.0) | Free, open source (MPL 2.0) |
| Status | Early, new builds most days | Public releases since 2024 |

## Where Koru is ahead

**Native to the Mac.** Koru is written in Swift with AppKit and SwiftUI and uses the WebKit that
ships with macOS, so engine updates and security fixes arrive with macOS updates. On macOS 26
and later it uses Liquid Glass like the rest of the system.

**Video that plays more often, today.** Zen's own FAQ says DRM-protected media such as Netflix,
Spotify, Disney+ and Apple Music doesn't play on macOS yet. Koru gets Apple's FairPlay from WebKit
and presents as Safari, so many of those services work. Netflix is the exception that often
fails, and there is no public fix. Zen has said DRM support is coming; we will update this when
it ships.

**Commands for people, agents and scripts.** Every Koru action is a command. The ⌘T bar, menus,
shortcuts, the `koru` command line and AI agents over MCP all run the same list. Agents work in
their own background tabs, never in yours. You can watch them, pause them, and give them a
profile of their own so they never see your sign-ins.

**Built in, no add-ons needed.** An ad and tracker blocker, cookie banner rejection and dark
pages come with Koru, each optional.

## Where Zen is ahead

Zen is a strong browser, and in several ways it is further along than Koru.

- **More platforms.** Zen runs on Windows, macOS and Linux, on Intel and ARM. Koru is Mac only.
- **Extensions.** Zen runs Firefox extensions. Koru runs Chrome extensions through WebKit,
  so some don't work, and none can talk to a password manager's Mac app.
- **Sync.** Zen syncs bookmarks, history, passwords and add-ons with Firefox Sync. Koru has no
  sync.
- **Passwords.** Zen saves passwords. Koru can't fill from Apple Passwords or use passkeys until
  the project has an Apple Developer ID.
- **Link previews.** Glance opens a link in a preview over the page. Koru has no link previews.
  It does have profiles, nested tab folders, split view and a sidebar you can hide.
- **Maturity.** Zen has had public releases since 2024 and builds on Firefox's long history.
  Koru is young.
- **Signed builds.** Koru builds are signed ad hoc, so macOS warns the first time you open a
  downloaded copy. Homebrew skips that step.

## Privacy

Both projects say they collect no telemetry. Zen's privacy policy says it stripped out Firefox's
built-in telemetry and adds, honestly, that it may have missed some. Koru never had telemetry to
remove: it is a new app with no server of its own. By itself it connects only to GitHub for
updates, to the ad blocker's filter list site when the blocker is on, to your
search engine when you search, and to the sites you visit for
their icons. The [full list](https://github.com/Saissaken/koru/blob/main/docs/PRIVACY.md) is public. A check in Koru's build fails if the code contacts any other host.

## Benchmarks

Measured on December 20, 2026, in one run on a GitHub Actions Mac (Apple M1, virtual), with
each browser in a fresh profile. Higher is better for the three suites; lower is better for
launch, memory and energy.

| Test | Koru | Zen |
| --- | --- | --- |
| Speedometer 3.1 | 8.1 | **11.9** |
| JetStream 3 | **119.2** | 74.0 |
| MotionMark 1.3 | **3942** | 624 |
| Launch | **4,577 ms** | 5,030 ms |
| Memory, 40 tabs | **3,981 MB** | 7,319 MB |
| Energy impact, 40 idle tabs | **57.9** | 115.6 |

Zen is ahead on Speedometer, the suite closest to using web apps. Koru is ahead on the rest:
JetStream, MotionMark, launch, and it uses about half the memory and energy with 40 tabs.
Closing the Speedometer gap is Koru's top performance work. One run on a cloud Mac is a first
look, not a verdict. The [benchmarks page](/koru/docs/browser-benchmarks/) has every browser we test, the method, and a new run every week.

## Sources

- [Zen Browser FAQ](https://docs.zen-browser.app/faq)
- [Zen Browser privacy policy](https://zen-browser.app/privacy-policy/)
- [Wikiwand (Wikipedia): Zen Browser](https://www.wikiwand.com/en/articles/Zen_Browser)
- [PiunikaWeb: Zen Browser DRM support for Netflix and Spotify](https://piunikaweb.com/2026/11/14/zen-browser-drm-support-netflix-spotify-playback/)
