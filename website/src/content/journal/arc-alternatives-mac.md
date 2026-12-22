---
title: "Arc alternatives for Mac, compared honestly"
description: "Arc stops working on December 22, 2026. Zen, Dia, Safari, Chrome, Helium and Koru: who each one fits, who it doesn't, and where to read more."
date: 2026-12-18
updated: 2026-12-22
author: The Koru team
tags: [compare, arc, mac, browsers]
draft: false
faq:
  - q: "What is the best Arc alternative for Mac?"
    a: "It depends on what you used Arc for. For a sidebar of tabs on the system engine, Safari or Koru. For Chrome extensions and Arc's own import, Dia. For Windows or Linux too, Zen or Helium. For Chrome's sync and reach, Chrome."
  - q: "When does Arc stop working?"
    a: "The Browser Company says Arc stops working on December 22, 2026. Export what you need before then."
  - q: "Can I bring my Arc spaces and tabs with me?"
    a: "Koru imports Arc spaces as profiles, with pinned tabs and their folders, favorites, history, bookmarks and sign-ins. Dia is reported to import from Arc too, per WindowsForum. For Safari, Zen, Chrome and Helium we found no Arc import, so plan to rebuild by hand."
  - q: "Do any of these browsers have vertical tabs like Arc?"
    a: "Yes. Safari 27.3 has opt-in vertical tabs, Zen and Koru are built around a sidebar, and Helium lists vertical tabs as a layout."
  - q: "Do these browsers run Chrome extensions?"
    a: "Dia and Helium run Chromium extensions, and Chrome runs its own store's. Koru runs many Chrome extensions through WebKit, but not all: no native messaging, DevTools panels or extension shortcuts yet. Zen runs Firefox add-ons, and Safari uses its own extensions."
---

The best Arc alternative for Mac depends on what you used Arc for. If you used it for a sidebar of tabs on the system engine, look at Safari or Koru. If you need Chrome extensions and an Arc import from its makers, look at Dia. If you also use Windows or Linux, look at Zen or Helium. Arc stops working on December 22, 2026, so pick one this week and keep Arc open until you have moved your tabs.

We make Koru, so weigh what we say about it. For every other browser we link what its makers or reporters wrote, and each has a one-against-one post where one exists.

## Zen

Zen is a free, open-source fork of Firefox with tabs in a sidebar. It runs on Windows, macOS and Linux, and syncs with a Mozilla account through Firefox Sync, according to its [FAQ](https://docs.zen-browser.app/faq). That FAQ also says it lacks DRM support on Windows and macOS because it has no Widevine license, so Netflix does not play.

**Fits** someone who wants Arc's layout on more than one operating system, with sync. **Doesn't fit** someone who watches DRM video on a Mac. See [Koru vs Zen](/koru/journal/koru-vs-zen/).

## Dia

Dia is the browser from Arc's makers, built on Chromium with an AI assistant inside, as [TechCrunch described](https://techcrunch.com/2025/06/11/the-browser-company-launches-its-ai-first-browser-dia-in-beta) at launch. [WindowsForum reports](https://windowsforum.com/news/dia-1-3-for-windows-adds-mac-sync-as-arc-shutdown-nears-migration-guide.449711/) that it imports from Arc, and [SuperchargeBrowser](https://www.superchargebrowser.com/library/dia-browser-vs-chrome-extensions/) covers its Chrome extensions. Dia is free with limits on AI use; Pro costs 20 US dollars a month, per [TechCrunch](https://techcrunch.com/2025/08/06/the-browser-company-launches-a-20-monthly-subscription-for-its-ai-powered-browser). Its [privacy policy](https://www.diabrowser.com/privacy) lists pages visited and assistant chats among the data it processes.

**Fits** someone who wants a built-in assistant, Chrome extensions and the closest path from Arc. **Doesn't fit** someone who wants no AI in the browser or no pages sent to a vendor. See [Koru vs Dia](/koru/journal/koru-vs-dia/).

## Safari

Safari 27.3, released with macOS 27.3 on December 14, 2026, adds opt-in vertical tabs and Adaptive Dark Mode, per [9to5Mac](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/). It also has [profiles](https://support.apple.com/en-au/105100) and syncs tabs, bookmarks and history through [iCloud](https://support.apple.com/guide/icloud/mm9b8da4f328/icloud).

**Fits** someone who mostly used Arc as a tab list and likes Apple Passwords and iCloud. **Doesn't fit** someone who wants Arc's tabs carried over, because we found no Arc import in the coverage. See [Safari vertical tabs: enough to replace Arc?](/koru/journal/safari-vertical-tabs-arc/) and [Koru vs Safari](/koru/journal/koru-vs-safari/).

## Chrome

Chrome runs on Windows, macOS, Linux, ChromeOS, Android and iOS, per [Wikipedia](https://en.wikipedia.org/wiki/Google_Chrome), and syncs passwords and passkeys through [Google Password Manager](https://developer.chrome.com/blog/passkeys-gpm-desktop). Google says it sends usage statistics and crash reports by default, and you can [turn that off](https://support.google.com/chrome/answer/14746339).

**Fits** someone who needs extensions, sync and the same browser on every device. **Doesn't fit** someone who wants no data sent to Google by default. See [Koru vs Chrome](/koru/journal/koru-vs-chrome/).

## Helium

Helium is a free Chromium-based browser with Google service dependencies removed. Its [site](https://helium.computer/) says it blocks ads, trackers, cookie banners and third-party cookies by default, supports Chromium extensions, lists vertical tabs as a layout, and is open source and in beta on desktop. Its [GitHub page](https://github.com/imputnet/helium) lists macOS, Linux and Windows, and says the code is licensed GPL-3.0. We have not used it enough to write a one-against-one post.

**Fits** someone who wants Chrome's extensions and engine with blocking on from the start. **Doesn't fit** someone who wants a stable release today, since the site says beta.

## Where Koru stands

Koru is a Mac-only, open-source browser written in Swift on WebKit, the engine that ships with macOS (Safari uses it too). It is young.

| | Koru today |
|---|---|
| Layout | Sidebar you hide with ⌘S, favorites, split view with ⌘\ |
| Spaces | Profiles, each with its own cookies and tabs |
| Arc import | `import.arc`: spaces become profiles, with pinned tabs, favorites, history, bookmarks and sign-ins |
| Extensions | Many Chrome extensions, including 1Password and Bitwarden; no native messaging yet |
| Blocking | Ad and tracker blocker and cookie banner rejection, built in |
| Account and telemetry | No account, no telemetry |
| Agents | Claude, Claude Code and Codex connect over MCP, in their own tabs |
| Passwords and passkeys | No Apple Passwords or passkeys until Koru has an Apple Developer ID; 1Password and Bitwarden extensions work |
| Platforms and sync | Mac only (macOS 15.4 or later); profiles move by export and import |

Koru loses to Safari on Apple Passwords, passkeys and iCloud, to Chrome and Dia on platforms and maturity, and to Zen on sync. Builds are signed ad hoc, so macOS warns the first time you open one. Read [Koru vs Arc](/koru/journal/koru-vs-arc/) for the full comparison.

## Sources

- [TechCrunch: Arc browser sunsets December 22](https://techcrunch.com/2026/10/22/arc-browser-sunsets-december-22-as-the-browser-company-doubles-down-on-dia/)
- [Zen Browser FAQ](https://docs.zen-browser.app/faq)
- [TechCrunch: Dia in beta](https://techcrunch.com/2025/06/11/the-browser-company-launches-its-ai-first-browser-dia-in-beta)
- [WindowsForum: Dia 1.3](https://windowsforum.com/news/dia-1-3-for-windows-adds-mac-sync-as-arc-shutdown-nears-migration-guide.449711/)
- [Dia privacy policy](https://www.diabrowser.com/privacy)
- [TechCrunch: Dia subscription](https://techcrunch.com/2025/08/06/the-browser-company-launches-a-20-monthly-subscription-for-its-ai-powered-browser)
- [9to5Mac: macOS 27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/)
- [Apple Support: profiles in Safari](https://support.apple.com/en-au/105100)
- [Helium](https://helium.computer/) and [Helium on GitHub](https://github.com/imputnet/helium)

If you have Arc spaces to move, choose Nightly in Koru's Settings › Updates (the stable build doesn't have the import yet), then press ⌘T and type "Import from Arc".
