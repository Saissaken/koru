---
title: "Keep work and home apart with profiles"
description: "Set up separate browser profiles for work and personal use on a Mac, with their own cookies, sign-ins, tabs, and history."
date: 2026-12-29
author: The Koru team
tags: [guide, profiles, work, privacy, mac]
draft: false
faq:
  - q: "Do Koru profiles have separate cookies?"
    a: "Yes. Each profile has its own cookies, sign-ins, website data, tabs, favorites, and history."
  - q: "Are extensions separate for each profile?"
    a: "No. An extension is installed once for every profile. Its storage, sign-ins, and data are kept separately in each profile."
  - q: "Can a work site always open in my Work profile?"
    a: "Yes. On the site, press ⌘T and run Always Open Site in Profile. Searches, popups, and agents' tabs stay where they are."
  - q: "Do profiles sync between Macs?"
    a: "No. You can export a profile and import it on another Mac. Tabs, favorites, and the name travel. Sign-ins and cookies do not."
  - q: "Can I lock only my Work profile?"
    a: "Yes. Choose it in Settings › Privacy › Lock with Touch ID."
---

Koru is a Mac browser with separate profiles for work and personal use, each with its own cookies and sign-ins. Safari and Chrome have profiles too, so the choice comes down to how you want to switch between them and send links to the right one. If you used Spaces in Arc, a Koru window shows one profile in much the same way.

## What a profile keeps apart

Each profile has its own cookies, sign-ins, website data, tabs, favorites, and history. You can be signed in to one mail account at work and another at home, on the same site.

Extensions are the exception. You install an extension once, and it's on or off for every profile. Each profile still keeps its own extension storage, sign-ins, and data.

## How to set up a Work profile

1. **Make it.** Press the + in the sidebar, type "Work", and press Return.
2. **Give it a color and icon.** Settings › Profiles has both. ⌘T "Profile Color" changes the color of the active profile.
3. **Sign in** to your work accounts while Work is on screen.
4. **Send work sites to it.** On a work site, press ⌘T and run "Always Open Site in Profile". The rule covers subdomains. Clicked links, typed addresses, and links from other apps then open there.
5. **Send an app's links to it.** Make Koru your default browser and open a link from the app, such as Slack or Mail. Then press ⌘T and run "Always Open Links from App in Profile".

A site's rule wins over an app's rule. Settings › Profiles also edits these rules.

## Switching and moving tabs

- ⌃1 to ⌃9 switch to a profile by its position.
- ⌥⌘→ and ⌥⌘← go to the next and previous profile. So does a two finger swipe left or right on the sidebar.
- ⌘N opens a window on the next profile that has none, so Work and home can sit side by side.
- To move a tab, drag it onto another profile's icon at the foot of the sidebar. The page opens again with that profile's sign-ins and closes in the first one.

## A profile or a container?

Use a profile when work and home should have separate tabs, favorites, and history. Use a container when you only need a second account on one site. A container is a separate set of sign-ins inside a profile: press ⌘T and run "Open in New Container". Its tabs carry a colored dot.

## Lock the Work profile

In Settings › Privacy › Lock with Touch ID, pick Work. Koru covers it at launch, and when you come back after the time you chose, 5 minutes by default. Unlock with Touch ID or your Mac's password. "Lock Profile Now" in ⌘T covers the window at once.

## Give agents a profile too

If you connect Claude or another agent to Koru, it can have a profile of its own: Settings › Agents › Agents work in, or ⌘T "New Profile for Agents". Its tabs and sign-ins stay there, and yours stay out of reach unless you share a site or a tab. Agents can't switch your profile, move your tabs between profiles, or change the site rules. The `koru` command line tool has the same limits.

## How Safari and Chrome do it

[Safari](https://support.apple.com/en-au/105100) 17 or later has profiles, made with Create Profile in the Safari menu. Each has its own history, cookies, website data, extensions, Tab Groups, and favorites. Extensions are available to all profiles and turned on or off in each one, and new profiles start with them off. Koru can't turn an extension on in one profile only, so Safari does more here. AutoFill, passwords, and privacy settings are shared. In Settings › Websites, Open Links With Profile sends a site to a profile, but only for links opened from outside Safari.

[Chrome](https://support.google.com/chrome/answer/2364824) profiles keep bookmarks, history, passwords, and other settings apart. You add one from the profile icon at the top right, and signing in to a Google Account is optional. If you do sign in, bookmarks, passwords, and settings can follow you to your other devices, which Koru doesn't do. Google also warns that anyone who has your device can switch to any profile on it.

## Where it falls short

- There is no sync. Export and import move a profile's tabs, favorites, and name, but not sign-ins or cookies.
- A profile alone does not protect you from someone using your Mac account. Lock it, and remember that the Mac's password also unlocks it.
- Searches, popups such as sign-in windows, and agents' tabs don't follow site rules.
- You can give a profile its own proxy, but it does not hide your address, because some connections go straight to the site. A VPN is the private option.

## Stable and Nightly

Stable is Koru 331, and it has what this guide describes, with two exceptions that are only in Nightly: changing the icon from ⌘T ("Profile Icon"), and opening a second window on the same profile. In Stable, change the icon in Settings › Profiles.

## Sources

- Koru docs: [profiles](https://github.com/Saissaken/koru/blob/main/docs/features/profiles.md), [containers](https://github.com/Saissaken/koru/blob/main/docs/features/containers.md), [profile colors](https://github.com/Saissaken/koru/blob/main/docs/features/profile-colors.md), [profile names](https://github.com/Saissaken/koru/blob/main/docs/features/profile-names.md), [Touch ID lock](https://github.com/Saissaken/koru/blob/main/docs/features/profile-lock.md), [profile proxy](https://github.com/Saissaken/koru/blob/main/docs/features/profile-proxy.md), [moving tabs](https://github.com/Saissaken/koru/blob/main/docs/features/move-tab-to-profile.md), [windows](https://github.com/Saissaken/koru/blob/main/docs/features/windows.md), [history](https://github.com/Saissaken/koru/blob/main/docs/features/history.md), [extensions](https://github.com/Saissaken/koru/blob/main/docs/features/extensions.md), and [agents](https://github.com/Saissaken/koru/blob/main/docs/features/agents-mcp.md)
- Apple: [profiles in Safari](https://support.apple.com/en-au/105100)
- Google: [profiles in Chrome](https://support.google.com/chrome/answer/2364824)

## Next

Make a Work profile, then read [leaving Arc](/koru/journal/leaving-arc/) if your Spaces still need a home.
