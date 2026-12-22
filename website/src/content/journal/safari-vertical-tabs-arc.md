---
title: "Safari vertical tabs: enough to replace Arc?"
description: Safari 27.3 adds vertical tabs, Adaptive Dark Mode and Siri tab cleanup. What that covers if you are leaving Arc, and what the coverage doesn't mention.
date: 2026-12-16
author: The Koru team
tags: [news, timely, safari, arc, mac]
draft: false
---

For many people leaving Arc, yes: Safari 27.3 may be enough. If what you used most was a sidebar of tabs, pinned tabs and dark versions of light sites, Safari now has all three, and it is already on your Mac. Safari's profiles can stand in for Arc's Spaces. The coverage we read doesn't mention a split view inside one window or a way to bring your Arc tabs across, so if you rely on those, check before you switch.

## What's new in Safari 27.3

Apple released macOS 27.3 on December 14, 2026. Three changes in Safari matter to Arc users:

- **Vertical tabs.** Opt-in. On the Mac the tabs sit on the left. You can pin tabs to the top by dragging them, and tab groups are part of it.
- **Adaptive Dark Mode.** Safari makes dark versions of sites that don't support dark mode. It darkens light backgrounds, inverts logos and graphics, and leaves already-dark sites alone. Developers can add tags to keep elements from being changed.
- **Siri for tabs.** On Apple Intelligence hardware, Siri can organize tabs by topic, rearrange and close them with natural language, and clean history by topic, site or time.

## How to turn on vertical tabs in Safari

Update to macOS 27.3, open Safari, and enable vertical tabs from the View menu. The beta coverage also says they can be turned on in Settings. They are off until you ask for them.

## Is Safari enough if you're leaving Arc?

Arc stops working on December 22, 2026, so the question has a date on it. A rough split:

**Safari 27.3 is probably enough if** you used Arc mostly as a vertical tab list with pinned tabs, you like Apple's passwords and iCloud, and you'd rather not install another browser.

**Look further if** you want to bring your Arc tabs and spaces with you, or you want two pages side by side in one window. Safari has had [profiles](https://support.apple.com/en-au/105100) since Safari 17, each with its own history, cookies and tab groups, so work and home can stay apart. But you rebuild them by hand: the coverage doesn't mention an Arc import. One other browser, Dia, is reported to import Arc's Spaces, pinned tabs, history and passwords. We haven't tested that.

For a full side-by-side, read [Koru vs Arc](/koru/journal/koru-vs-arc/). For how Koru and Safari differ in general, read [Koru vs Safari](/koru/journal/koru-vs-safari/).

## Where Koru stands

Koru and Safari draw pages with the same engine, WebKit. So the choice is about what surrounds the page, not how it looks.

What Koru has today:

- A sidebar with favorites, New Tab, and your tabs. ⌘S shows or hides it (`sidebar.toggle`), and Settings › Appearance puts it on the left or right.
- Profiles that act like Arc's spaces: each has its own cookies, sign-ins, tabs and favorites. Two fingers sideways on the sidebar switch profiles, and ⌥⌘→ and ⌥⌘← do the same.
- Import from Arc, Chrome and Safari (`import.arc`, `import.chrome`, `import.safari`). Each Arc space becomes a profile, and pinned tabs keep their folders. Arc's favorites, history, bookmarks and sign-ins come along.
- Split view with ⌘\.
- Dark pages: light pages are drawn dark while the Mac is in Dark Mode, and ⇧⌘D (`darkPages.toggleForSite`) flips one site and remembers it.
- A ⌘T command bar. With Apple Intelligence you can type a sentence such as "close all YouTube tabs" and Koru previews before it closes anything (`commandBar.ask`).
- Tabs unused for 15 minutes go to sleep to save memory (`settings.hibernation`).

Where Safari is ahead, and likely to stay ahead for a while: Apple Passwords and passkeys, iCloud sync with your iPhone and iPad, extensions, and years of maturity. Koru has none of the first three yet, and it is early software. If you live in Apple's ecosystem, that matters more than anything on the list above.

## Sources

- [9to5Mac: Apple releases macOS 27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/) (December 14, 2026)
- [TechRadar: Safari gets vertical tabs and a new way to make any site dark](https://techradar.com/computing/browsers/safari-finally-gets-vertical-tabs-and-a-new-way-to-make-any-site-dark-all-thanks-to-ios-27-3) (November 3, 2026)
- [MacRumors: Arc will stop working December 22](https://macrumors.com/2026/12/14/arc-browser-mac-will-stop-working-december-22) (December 14, 2026)
- [Apple Support: Use profiles in Safari on Mac](https://support.apple.com/en-au/105100)

If you want to see Koru's import, choose Nightly in Settings › Updates (the stable build doesn't have it yet), then press ⌘T and type "Import from Arc".
