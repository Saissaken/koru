---
title: "Why we built Koru on WebKit"
description: "Why Koru draws pages with WebKit, what that gives us, and what it costs today: extensions, DRM video, speed against Safari and Chrome, and what Apple keeps for Safari."
date: 2026-12-20
author: The Koru team
tags: [timely, webkit, engineering, extensions, drm, benchmarks, mac]
draft: false
faq:
  - q: "Why does Koru use WebKit?"
    a: "WebKit is the engine that ships with macOS, and apps use it through WKWebView. It lets Koru stay a small, native Swift app instead of shipping and patching its own copy of a huge engine."
  - q: "Does Koru run Chrome extensions?"
    a: "Many of them. WebKit runs Manifest V2 and V3 extensions through WKWebExtensionController, which needs macOS 15.4. Automatic updates, native messaging, extension keyboard shortcuts and context menu items are not supported yet."
  - q: "Does Netflix work in Koru?"
    a: "Not reliably. FairPlay video runs in WKWebView, but apps get no API for it. Many services work with the Safari user agent Koru sends, and Netflix often fails in WebKit browsers other than Safari. There is no public fix, and Widevine is not possible."
  - q: "Is Koru the same engine as Safari?"
    a: "The same engine family, not the same build. Safari runs its own newer copy of WebKit inside macOS, while apps get the system copy. In our controlled runs, part of the speed gap with Safari comes from that newer copy and part from the app around the page, which we are looking into."
---

Koru uses WebKit because it is the engine that ships with macOS, and any Mac app can use it
through [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview). That lets Koru
be a small, native Swift app instead of a copy of a huge engine that we would have to ship and
patch ourselves. It also costs us some things, and this post lists them.

## Why not Chromium or Gecko?

This is our reasoning, and it is modest. We wanted a Mac-native browser.

- **Chromium** would mean carrying our own copy of a very large engine and keeping it patched.
  That is a full-time job for a team much bigger than ours.
- **Gecko** has no system copy on the Mac either, so it would mean the same: shipping and
  patching our own engine.
- **WebKit** is already on every Mac, and apps are meant to use it through WKWebView.

So the choice was less about WebKit being perfect and more about what a small team can keep
safe and current. We say what it costs below.

## Is it the same engine as Safari?

The same engine family, but not the same build. Safari doesn't run on the system WebKit that
apps get. It runs its own newer copy, a staged framework inside a protected part of macOS. So
"Koru and Safari share WebKit" is true, and it is also why Safari can be ahead of us on a page
we both draw.

We measured how much that matters, in controlled runs on GitHub's macOS runners in December
2026. A plain app with one WKWebView scores about 85% of Safari on Speedometer 3.1. Koru scores about 90% of that plain app, whether its features are on or off.
Each feature costs less than the run-to-run noise, which is 15% or more. The rest of the gap
seems to be in the app around the page, and we are looking into it.

## Chrome extensions

WebKit can run Chrome extensions through
[WKWebExtensionController](https://developer.apple.com/documentation/webkit/wkwebextensioncontroller),
for Manifest V2 and V3. It needs macOS 15.4, which Koru needs anyway. You can install from a
Chrome Web Store link or id, a folder, a `.zip` or a `.crx`. To open an extension's popup,
press ⌘T and type its name. There are
no permanent toolbar buttons.

Not yet:

- Automatic updates.
- Native messaging. A password manager's connection to its desktop app doesn't work.
- Extension keyboard shortcuts.
- Context menu items.

The extensions we have checked are listed in `docs/EXTENSIONS.md` in the repository.

## DRM video

FairPlay and EME run inside WKWebView, but there is no app API for them. Many services work
with a Safari user agent, and Koru sends one. Netflix often fails in WebKit browsers other than
Safari, and there is no public fix. Here is [a report of the same problem in another WebKit
browser](https://orionfeedback.org/d/12048-orion-doesnt-work-with-some-video-playback-netflix).
Widevine is not possible with WebKit.

## What Apple keeps for Safari

Some things are blocked because Koru is not Safari:

- **Web Push with the tab closed.** There is no public WKWebView API for it.
- **Apple Passwords and passkeys.** They need entitlements that Apple grants, and the project
  needs a Developer ID first.
- **iCloud Tabs, Tab Groups sync and iCloud Private Relay.** These are Safari only.

## What WebKit gives us

- **Web Inspector** is WebKit's own, the same as Safari's.
- **Ad blocking** uses EasyList and EasyPrivacy, converted to WebKit content rules and applied
  before a request is made, with no JavaScript in the page. Filters WebKit can't express
  (scriptlets, extended CSS, regex) are skipped.

## Benchmarks: Koru is slower today

Every week we run the same tests on Koru and about twenty other Mac browsers. Here are Koru,
Safari and Chrome from one run on December 20,
2026, on a GitHub Actions macOS runner (a virtual Apple M1 with 3 cores and 7 GB). It is a
single run, and runners vary. Higher is better, except memory and energy.

| Test | Koru | Safari | Chrome |
| --- | --- | --- | --- |
| Speedometer 3.1 | 8.1 | 18.4 | 18.8 |
| JetStream 3 | 119.2 | 163.9 | 197.6 |
| Memory, 40 tabs (every process the browser started) | 3,981 MB | 9,348 MB | 6,510 MB |
| Energy impact, 40 idle tabs (Activity Monitor) | 57.9 | 68.9 | 158.8 |

Koru loses on speed today, on both tests. The Speedometer gap in this table is wider than in
our controlled runs above, and it moves from week to week; finding out why is open work. The memory and energy rows are one run on a virtual
machine, so read them as a first look, not a result. The method and the full numbers are on the
[benchmarks page](/koru/docs/browser-benchmarks/).

## Where Koru stands

| Works today | Doesn't work yet, or can't |
| --- | --- |
| WebKit through WKWebView, the engine macOS ships | Speed on par with Safari and Chrome |
| Chrome extensions, Manifest V2 and V3, from ⌘T | Extension updates, native messaging, shortcuts and context menu items |
| FairPlay video on many services | Netflix, often; Widevine |
| Web Inspector, same as Safari's | Web Push with the tab closed |
| Ad blocking with WebKit content rules | Apple Passwords and passkeys until we have a Developer ID |
| No account, no telemetry | iCloud Tabs, Tab Groups sync, Private Relay |

For a side-by-side with Safari, read [Koru vs Safari](/koru/journal/koru-vs-safari/). For the
bigger picture, read [Introducing Koru](/koru/journal/introducing-koru/).

## Sources

- [Apple: WKWebView](https://developer.apple.com/documentation/webkit/wkwebview)
- [Apple: WKWebExtensionController](https://developer.apple.com/documentation/webkit/wkwebextensioncontroller)
- [Orion feedback: video playback on Netflix](https://orionfeedback.org/d/12048-orion-doesnt-work-with-some-video-playback-netflix)

Next: read the [benchmarks page](/koru/docs/browser-benchmarks/), or press ⌘T and install an
extension to try it.
