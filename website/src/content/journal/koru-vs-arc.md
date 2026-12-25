---
title: "Koru vs Arc: an honest comparison"
description: Arc stops working on December 22, 2026. How Koru compares on engine, extensions, passwords, privacy and agents, and what Arc still does better.
date: 2026-12-16
updated: 2026-12-25
author: The Koru team
tags: [comparison, arc, mac, browsers]
draft: false
compare: arc
faq:
  - q: "Is Koru a good replacement for Arc?"
    a: "For many Arc users, yes. Koru shares Arc's layout, with tabs in a sidebar you can hide, a ⌘T command bar, favorites that keep their tab, profiles and split view. It runs on WebKit instead of Chromium, needs no account, and is open source. It is younger than Arc and has no password autofill, passkeys or sync."
  - q: "When does Arc stop working?"
    a: "The Browser Company says Arc stops working on Mac and Windows on December 22, 2026. Accounts are deactivated and personal data is deleted within 30 days."
  - q: "Can I import my Arc spaces and tabs into Koru?"
    a: "Yes. Press ⌘T and choose Import from Arc, or use the card in the sidebar. Each space comes over as a profile, with pinned tabs, folders, favorites, history, bookmarks and sign-ins. See the guide: Arc shuts down on December 22. Here's how to move to Koru."
  - q: "Does Koru run Chrome extensions like Arc?"
    a: "Yes, many of them. Koru installs extensions from the Chrome Web Store and runs them through WebKit's web extension API. Extensions from the store update by themselves. Unlocking a password manager through its Mac app is not supported."
  - q: "Is Koru faster than Arc?"
    a: "We don't know: Arc wouldn't open our test pages without a sign-in, so we have no numbers for it. Koru's results against Chrome, Safari, Zen and more are on the benchmarks page."
---

Koru and Arc look alike on purpose: tabs in a sidebar, a command bar on ⌘T, favorites that keep
their tab, and the page as a rounded card with no title bar. The difference is underneath and
in the future. Arc is built on Chromium, needs an account, and stops working on December 22,
2026. Koru is built on the Mac's own WebKit, needs no account, is open source, and is early
work that ships new builds most days.

## The short verdict

**Choose Koru if** you want Arc's sidebar-first layout in a native Mac app that keeps being
developed, with no account, no telemetry, open source code, and every action available to
keyboard, scripts and AI agents.

**Choose something else if** you depend on a password manager that unlocks through its Mac app,
passwords filled by the browser, sync, or Windows. Our
[list of Arc alternatives](/koru/journal/arc-alternatives-mac/) says who each one fits.

## At a glance

| | Koru | Arc |
|---|---|---|
| Engine | WebKit, the system engine of macOS | Chromium (Blink) |
| Platforms | Mac (macOS 15.4 or later) | Mac and Windows, until December 22, 2026 |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit, with automatic updates | Chrome extensions |
| DRM video | FairPlay through WebKit; Netflix often fails | Not checked for this post |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Saved in Arc |
| Account | None | Arc account; deactivated after shutdown |
| Telemetry | None | Not checked for this post |
| AI and agents | Optional, on-device with Apple Intelligence; Claude, Codex and ChatGPT connect over MCP | Not compared; Arc is no longer developed |
| Price and source | Free, open source (Apache 2.0) | Free, proprietary |
| Status | Early, new builds most days | In maintenance since 2025; shuts down December 22, 2026 |

## Where Koru is ahead

**It keeps going.** The Browser Company put Arc in maintenance mode in 2025 and has set a date
for it to stop working. Koru is in active development, and its code is public, so it doesn't
depend on one company's plans.

**No account.** Koru never asks you to sign in. Profiles, history and settings stay on your
Mac. Koru connects by itself only to GitHub for updates, to the ad blocker's filter list site
when the blocker is on, to your
search engine when you search, and to the sites you visit for
their icons. The [full list](https://github.com/Saissaken/koru/blob/main/docs/PRIVACY.md) is public.

**Native.** Koru is written in Swift with AppKit and SwiftUI and uses the WebKit that ships with
macOS. On macOS 26 and later it uses Liquid Glass.

**Agents and scripts.** Every Koru action is a command. The ⌘T bar, menus, shortcuts, the
`koru` command line and AI agents over MCP all run the same list. Agents work in their own
background tabs, never in yours. You can watch them, pause them, and give them a profile of
their own so they never see your sign-ins.

**Built in.** An ad and tracker blocker, cookie banner rejection and dark pages come with Koru,
each optional.

## Where Arc is ahead

Arc earned its fans, and some of what it does Koru can't match yet.

- **Chrome extensions.** Arc runs them as Chrome does. Koru runs them through WebKit,
  so some don't work, and none can talk to a password manager's Mac app.
- **Passwords.** Arc keeps saved passwords. Koru can't fill from Apple Passwords or use
  passkeys until the project has an Apple Developer ID.
- **Maturity.** Arc had years of public releases behind it. Koru is young, and builds are
  signed ad hoc, so macOS warns the first time you open a downloaded copy.
- **Arc's own ideas.** Some features exist only in Arc. Koru takes some of Arc's ideas, but not
  all of them.
- **Signed and notarized.** Koru builds are signed ad hoc, so macOS warns the first time you open
  a downloaded copy. Homebrew skips that step.

## Moving from Arc

Koru imports from Arc: each space becomes a profile, with pinned tabs and folders, favorites,
history, bookmarks and sign-ins. The import is in Stable since Koru 331. Press ⌘T and choose **Import from Arc**, or use the card in the
sidebar. The [step-by-step guide](/koru/journal/leaving-arc/) says what comes over and what
doesn't.

## Benchmarks

Arc is in our weekly benchmark, but on the test Mac it never opened our test pages: it asks you
to sign in first, and nobody signs in there. So we have no numbers for Arc, and with Arc
stopping on December 22 we won't chase them. The [benchmarks page](/koru/docs/browser-benchmarks/) has every browser we test, the method, and a new run every week.

## Sources

- [TechCrunch: Arc browser sunsets December 22 as The Browser Company doubles down on Dia](https://techcrunch.com/2026/10/22/arc-browser-sunsets-december-22-as-the-browser-company-doubles-down-on-dia/)
- [9to5Mac: Arc browser gets a sunset date and users have two months to move on](https://9to5mac.com/2026/10/22/arc-browser-gets-a-sunset-date-and-users-have-two-months-to-move-on/)
- [Wikipedia: Arc (web browser)](https://en.wikipedia.org/wiki/Arc_(browser))
