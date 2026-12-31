---
title: "Koru's roadmap for 2027"
description: "What Koru is working on for 2027: speed, memory, a current macOS look, and a file viewer, plus what is blocked and what we don't plan."
date: 2026-12-31
author: The Koru team
tags: [engineering, roadmap, mac, webkit, performance, passkeys]
draft: false
faq:
  - q: "When will Koru support passkeys and Apple Passwords?"
    a: "There is no date. Both need releases signed with an Apple Developer ID and an entitlement that Apple grants on request. The signing scripts are written but turned off."
  - q: "Will Koru add sync?"
    a: "No, sync is not planned. Profiles move between Macs with export and import."
  - q: "Is the file viewer in the Stable build?"
    a: "Not yet. On December 31, 2026 it is in Nightly only. The current Stable is Koru 331, from December 22, 2026."
  - q: "Where can I see the live roadmap?"
    a: "The roadmap page in the docs is built from the backlog file in the repository, so it shows what is started, what comes next, and what is not planned."
---

For 2027, Koru is working on speed, memory use, a look that matches current macOS, a finished file viewer, and more languages. Passkeys and notarized downloads wait until releases are signed with an Apple Developer ID, and a few things are blocked by WebKit or the sandbox. There are no dates here: this is the [backlog](https://github.com/Saissaken/koru/blob/main/docs/BACKLOG.md) in plain words, and it can change.

## What are we working on now?

**Speed.** Opening a page in a new tab got about twice as slow in our automated tests. A new tab now starts loading at once. Cookie banner rules were nearly all of what our features added, so each frame now gets only its own. Runs from December 19 to 21 were still about twice our baseline. Profiling shows Koru's own work is about 10 ms a tab. Much of the rest is a wait before the page starts to load, and it swings from run to run. We still need a new baseline from release builds.

Speedometer is the other gap. In the [December 27, 2026 run](/koru/docs/browser-benchmarks/), Koru scored 8.9, Safari 12.9, and Chrome 19.9. Higher is better. JetStream 3 was close to Safari (120.0 and 120.5) and behind Chrome (135.0). It was one run on a virtual machine, so read it with care. We said [earlier](/koru/journal/why-koru-uses-webkit/) that part of the gap with Safari seems to be in the app around the page. We don't know yet how much we can close.

**Memory.** In our tests with 20 tabs, WebKit's processes held 1,614 MB, and 95 MB once 19 tabs were asleep. What's left is to set reliable targets from more runs, so a change that uses more memory gets caught.

**Looks.** We've started making Koru look like current macOS: a System Settings layout, Liquid Glass materials, and SF Symbols in colored tiles.

**File viewer.** Markdown, JSON, CSV, and code can show formatted in a tab, with a Raw switch. It is started, not finished, and it is in Nightly only.

**Benchmarks.** We already run public benchmarks against other Mac browsers every week. Next is battery life, measured by hand on a real Mac laptop. A virtual machine has no battery.

**Languages.** In Nightly, the app is translated into every macOS interface language; Stable has 11 translations. What's left is fixes from screenshot checks, and the website and docs.

## What waits for an Apple Developer ID?

Koru is signed ad hoc today, so macOS asks you to choose Open Anyway for a download. The [signing scripts](https://github.com/Saissaken/koru/blob/main/docs/features/signing.md) are written but turned off. Once releases are signed with a Developer ID, these become possible:

- **Notarized downloads** that open without Open Anyway.
- **Passkeys and Apple Passwords.** These also need an entitlement that Apple grants on request, and signing in to a real site still has to be checked.
- **Address and card autofill.** Koru can already fill name, email, phone, company, and address from your Contacts card when you ask. It stores no cards, and we won't build our own password or card store.
- **Checking [watched pages](https://github.com/Saissaken/koru/blob/main/docs/features/watch-page.md) while Koru is closed.** This needs a helper that starts at login. Today, checks run only while Koru is open.

## What do WebKit and the sandbox block?

- **Native messaging** for password managers such as 1Password and Bitwarden. WebKit hands an extension's messages to Koru, and the sandbox doesn't let Koru start the password manager's helper. [Sign in inside the extension](https://github.com/Saissaken/koru/blob/main/docs/features/extensions.md) instead.
- **Web Push with the tab closed.** There is no public API for apps like Koru. Web notifications work while the tab is open.
- **DNS-over-HTTPS per profile.** WebKit has no separate resolver for each profile. A proxy per profile already works.

## The short version

| Item | State | Depends on |
| --- | --- | --- |
| New tab speed and Speedometer gap | Started, open questions | Profiling and more runs |
| Memory targets | Measured, targets left | More test runs |
| Current macOS look | Started | Checks against Apple's screenshots |
| File viewer | Started, Nightly only | Finishing the work |
| Battery results | Next | A real Mac laptop |
| Website and docs in other languages | Left to do | Translation work |
| Notarized downloads | Scripts written, off | Apple Developer ID |
| Passkeys and Apple Passwords | Blocked | Developer ID and Apple's entitlement |
| Watched pages while closed | Next | Developer ID and a login helper |
| Native messaging | Blocked | WebKit and the sandbox |

## What don't we plan?

Sync, Boosts (custom styles per site), Peek, Spaces as such (profiles and folders cover them), a mini media player in the sidebar, and web panels. There is also [no version for Windows, Linux, iPhone, or iPad](/koru/journal/introducing-koru/) planned for now.

## How can you follow it?

The [roadmap page](/koru/docs/roadmap/) is built from the backlog, and the app shows what's new after an update. The current Stable is Koru 331, from December 22, 2026. Nightly is at 402 today.

## Sources

- [Koru backlog](https://github.com/Saissaken/koru/blob/main/docs/BACKLOG.md)
- [Koru docs: signing with a Developer ID](https://github.com/Saissaken/koru/blob/main/docs/features/signing.md)
- [Koru docs: Chrome extensions](https://github.com/Saissaken/koru/blob/main/docs/features/extensions.md)
- [Koru docs: watch a page](https://github.com/Saissaken/koru/blob/main/docs/features/watch-page.md)
- [Koru benchmarks](/koru/docs/browser-benchmarks/)

Next: read the [roadmap page](/koru/docs/roadmap/).
