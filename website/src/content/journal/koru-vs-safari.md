---
title: "Koru vs Safari: an honest comparison"
description: Koru and Safari share one engine, WebKit. How they differ on commands, agents, passwords, sync, extensions and privacy, and where Safari is ahead.
date: 2026-12-16
updated: 2026-12-18
author: The Koru team
tags: [comparison, safari, webkit, mac, browsers]
draft: false
compare: safari
faq:
  - q: "Does Koru use the same engine as Safari?"
    a: "Yes. Koru draws pages with WebKit, the copy that ships with macOS, the same engine Safari uses. Engine updates and security fixes arrive with macOS updates, and sites see Koru as the Safari on your Mac."
  - q: "Why use Koru instead of Safari?"
    a: "For the way it works, not the engine. Koru is built around a sidebar you can hide and a ⌘T command bar that runs every action, and the same commands are open to the koru command line and to AI agents over MCP. It is open source, with no account."
  - q: "Does Koru work with Apple Passwords, passkeys and iCloud?"
    a: "Not yet. Filling from Apple Passwords and using passkeys need an entitlement Apple grants only to apps signed with an Apple Developer ID, which the project doesn't have yet. Koru has no iCloud sync. Safari has all of these."
  - q: "Does Netflix play in Koru like in Safari?"
    a: "Not reliably. Netflix lists Safari on Mac with up to Ultra HD. Koru gets the same FairPlay DRM from WebKit and many services work, but Netflix often refuses WebKit browsers other than Safari."
  - q: "Is Koru faster than Safari?"
    a: "Not on every test. In our first run on the same Mac, Safari scored about 46% higher on Speedometer 3.1, Koru scored about 9% higher on JetStream 3, and Koru used less than half the memory with 40 tabs open. Both use the same engine, so the Speedometer gap is Koru's own cost, and we are working on it."
---

Koru and Safari use the same engine: WebKit, the copy that ships with macOS. So the difference
isn't how pages are drawn, it's everything around them. Safari is Apple's browser, tied into
iCloud, Apple Passwords, passkeys and Apple Pay, on Mac, iPhone and iPad. Koru is a small,
open-source Mac app built around a sidebar, a command bar, and commands that people, scripts and
AI agents share. If you rely on Apple's ecosystem, Safari is hard to beat. If you want a
keyboard-first browser that agents can drive, try Koru.

## The short verdict

**Choose Koru if** you want every action in a ⌘T command bar, a browser that AI agents and
scripts can drive safely, profiles with their own sign-ins, and open source code.

**Choose Safari if** you need Apple Passwords and passkeys, iCloud sync with your iPhone and
iPad, Safari extensions, Netflix in Ultra HD, or a browser that is already mature and notarized.

## At a glance

| | Koru | Safari |
|---|---|---|
| Engine | WebKit (system copy) | WebKit |
| Platforms | Mac (macOS 15.4 or later) | Mac, iPhone and iPad |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit | Safari extensions from the Mac App Store |
| DRM video | FairPlay; Netflix often fails | FairPlay; Netflix up to Ultra HD |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Apple Passwords and passkeys |
| Sync | None | iCloud: tabs, bookmarks, history, Tab Groups, profiles, Reading List |
| Privacy | No telemetry, no account; ad and tracker blocker built in | Intelligent Tracking Prevention, third-party cookies blocked by default |
| AI and agents | No built-in AI; Claude, Codex and ChatGPT connect over MCP | Apple Intelligence summaries in Reader; Siri can organize tabs (macOS 27.3) |
| Price and source | Free, open source (Apache 2.0) | Free with macOS; its engine, WebKit, is open source |
| Status | Early, new builds most days | Mature, ships with macOS |

## Where Koru is ahead

**Every action is a command.** Press ⌘T and one field opens addresses, searches, finds open tabs
and history, and runs any command, from "Split View" to "Clear History". Any command can have
keyboard shortcuts.

**Built for agents and scripts.** The same commands are open to the `koru` command line and to
AI agents over MCP. Claude, Claude Code and Codex connect from Settings; ChatGPT through a
temporary tunnel. Agents work in their own background tabs, never in yours. You can watch them,
pause them, and give them a profile of their own so they never see your sign-ins. Agents never
see what a password field holds.

**The page is the app.** No toolbar and no title bar: the page fills the window as a rounded
card, and the sidebar hides with ⌘S and comes back when the pointer reaches the edge. Favorites
keep their own tab, so clicking one never opens a copy.

**Profiles with rules.** Each profile has its own cookies, sign-ins and tabs, and a site can
always open in the profile you choose.

**Open and on your Mac.** The whole app is open source. There is no account and no telemetry.
By itself, Koru connects only to GitHub for updates, to the ad blocker's filter list site when
the blocker is on, and to your search engine when you search.

## Where Safari is ahead

Safari is a very good browser, and we use its engine for a reason. Today it is ahead in a lot.

- **Passwords and passkeys.** Safari fills from Apple Passwords and uses passkeys. Koru can't
  until the project has an Apple Developer ID and Apple's permission.
- **iCloud.** Safari syncs open tabs, bookmarks, history, Tab Groups, profiles and the Reading
  List across Mac, iPhone and iPad. Koru has no sync and runs only on the Mac.
- **Extensions.** Safari has extensions from the Mac App Store, signed and reviewed by Apple.
  Koru installs Chrome Web Store extensions instead, without automatic updates yet.
- **Video.** Netflix lists Safari on Mac with up to Ultra HD. In Koru, Netflix often fails.
- **Vertical tabs and dark pages, too.** Since Safari 27.3, released with macOS 27.3 on
  December 14, 2026, Safari can show tabs in a vertical sidebar and darken light websites with
  Adaptive Dark Mode. Koru has had both, and now Safari does too.
- **Privacy tools.** Intelligent Tracking Prevention, third-party cookie blocking by default,
  HTTPS upgrades and alerts when a saved password shows up in a data leak.
- **Maturity.** Safari ships with every Mac, is signed and notarized by Apple, and has years of
  releases behind it. Koru's
  builds are signed ad hoc, so macOS warns the first time you open a downloaded copy.

## Benchmarks

Because Koru and Safari share WebKit, we expected page rendering to be close. What Koru adds on
top, like its sidebar, scripts and features, has a cost, and that's what we measure. First
results, from one run on a GitHub Actions Mac on December 18, 2026 (higher is better, except
memory and energy):

| Test | Koru | Safari |
| --- | --- | --- |
| Speedometer 3.1 | 7.89 | **11.5** |
| JetStream 3 | **110.7** | 101.9 |
| MotionMark 1.3 | 3217 | no result yet |
| Memory, 40 tabs | **4.6 GB** | 9.9 GB |
| Energy impact, 40 idle tabs | **60.7** | 76.2 |

Safari wins Speedometer, the test closest to using web apps, by a wide margin. Since the engine
is the same, that gap is Koru's own overhead, and closing it is our top performance work. Koru
is ahead on JetStream and uses less than half the memory with 40 tabs, though one run on a
cloud Mac is a first look, not a verdict. The [benchmarks page](/koru/docs/browser-benchmarks/)
explains the method and is updated every week, with more browsers.

## Sources

- [WebKit](https://webkit.org/)
- [Apple: Safari privacy](https://www.apple.com/uk/safari/privacy/)
- [Apple Support: What Safari data syncs with iCloud](https://support.apple.com/guide/icloud/mm9b8da4f328/icloud)
- [Apple Support: Get extensions to customize Safari on Mac](https://support.apple.com/guide/safari/sfri32508)
- [Netflix Help: Supported browsers and system requirements](https://help.netflix.com/en/node/30081)
- [9to5Mac: Apple releases macOS 27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/)
- [MacRumors: Apple releases macOS 27.3](https://macrumors.com/2026/12/14/apple-releases-macos-27-3)
- [9to5Mac: Safari summaries with Apple Intelligence](https://9to5mac.com/2024/07/30/safari-gets-apple-intelligence-upgrade-in-ios-181-with-new-summarize-feature)
