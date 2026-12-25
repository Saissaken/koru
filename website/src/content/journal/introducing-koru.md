---
title: Introducing Koru
description: Koru is a fast, minimal, open-source browser for Mac, written in Swift on WebKit. What it is, why we're building it, and what works today.
date: 2026-12-16
updated: 2026-12-25
author: The Koru team
tags: [koru, announcement, mac, webkit, open source]
draft: false
---

Koru is a web browser for the Mac. It is written in Swift, draws pages with WebKit, the engine
that ships with macOS, and is open source under the Apache 2.0 license. There is no account and
no telemetry. Every action in Koru is a command, so you, an AI agent and a shell script all use
the same list. It is early work, and this post says plainly what works and what doesn't yet.

## Why another browser

We wanted a browser that feels like it was made for the Mac, stays out of the
way of the page, and treats the keyboard, scripts and agents as first-class ways to use it. We
couldn't find it, so we started building it.

The name comes from the koru, the curled frond of a fern as it starts to open. It stands for new
growth, which is where this project is.

## What we believe

**Native.** Koru uses AppKit, SwiftUI and the system WebKit. No Chromium and no Electron. On
macOS 26 and later it uses Liquid Glass like the rest of the system.

**Minimal.** The page is the app. Tabs live in a sidebar you can hide with ⌘S. There is no
toolbar and no title bar: the page fills the window as a rounded card.

**Fast.** Quick to open and light with many tabs. Tabs you haven't used for a while go to sleep
and wake when you come back. We measure the main flows on every change and fail the build when
one gets slower. More on that below.

**Engineered.** Every action is declared once as a command. The command bar (⌘T), the menus,
keyboard shortcuts, AI agents over MCP and the `koru` command line all run the same commands.
Nothing is reachable only by clicking.

**Yours.** No account, no telemetry, no server of our own. The code is public on GitHub, and
anyone can read, build and change it.

## Every action is a command

This is the idea the rest of Koru is built around. Press ⌘T and you get one field that opens
addresses, searches the web, finds open tabs and history, and runs any command: "Split View",
"Clear History", "Block or Allow Ads on This Site", "Settings".

The same commands are open to software. From Terminal:

```sh
koru tabs.open example.com
```

And from an AI agent. Claude, Claude Code and Codex connect from Settings › Agents; ChatGPT
connects through a temporary tunnel you start yourself. Agents work in their own background
tabs, marked ✦, so your tab never changes under you. **Follow** shows what an agent does, live.
**Stop** pauses it. You can give agents a profile of their own, so they never see your
sign-ins, and you choose which sites, if any, they may use signed in. Agents never see what a
password field holds.

Koru ships no AI model of its own. Its optional page summaries, translation and questions use
Apple's on-device model on macOS 26. If you use an agent, it is the one you already chose.

## What works today

- Tabs in a sidebar, saved per profile, with back and forward history that survives a restart.
- The ⌘T command bar for addresses, search, open tabs, history and commands.
- Profiles, each with its own cookies, sign-ins, tabs and favorites. Sites can always open in a
  chosen profile.
- Favorites that keep their own tab, so clicking one never opens a duplicate.
- Split view: two to four tabs side by side.
- Find in page (⌘F), printing, Save as PDF and private windows.
- Many Chrome extensions, installed from the Chrome Web Store and updated daily.
- Tabs that sleep when unused and wake when you return.
- An ad and tracker blocker (EasyList and EasyPrivacy), cookie banner rejection and dark pages.
  Each can be turned off.
- Downloads, site information from the lock, and permission prompts for camera, microphone,
  location and notifications, remembered per site.
- Keyboard shortcuts for any command, changed in Settings.
- Updates that download quietly and install when you quit. Koru never restarts on its own.

## What isn't there yet

We would rather you hear this from us than find out on day one.

- **Passwords and passkeys.** Koru can't fill from Apple Passwords or use passkeys yet. Apple
  grants that permission only to apps signed with an Apple Developer ID, and the project doesn't
  have one yet. Until then, copy a password from the Passwords app.
- **Signing.** Builds are signed ad hoc and not notarized, so macOS warns you the first time you
  open a downloaded copy. Installing with Homebrew skips that step. Updates are always checked
  against the project's own signing key.
- **Extensions.** Not every Chrome extension works in WebKit, and none can talk to a password
  manager's Mac app.
- **DRM video.** Many services work, because Koru presents as Safari. Netflix often refuses
  WebKit browsers other than Safari, and there is no public fix.
- **Sync.** There is none, and none is planned. Profiles move between Macs with export and
  import.
- **Mac only.** There is no Koru for Windows, Linux, iPhone or iPad, and none is planned for now.
- **Young.** A new build ships most days. Expect rough edges.

## How we measure speed

We don't claim Koru is faster than any other browser, because we haven't measured that yet.
What we do measure is Koru against itself. Every change runs benchmarks for the flows people use
most: launch, opening ⌘T, typing in it, switching tabs and profiles, loading a page, putting
tabs to sleep and waking them, memory. If a flow gets slower than its baseline, the build fails.
The [benchmarks page](/koru/docs/benchmarks/) shows the numbers and the hot spots we are working
on.

Head-to-head benchmarks against Safari, Chrome, Zen and Dia, with standard suites like
Speedometer, are coming. We will publish them here, including the ones we lose.

## How to try it

Koru needs macOS 15.4 or later. Install it with Homebrew:

```sh
brew tap saissaken/koru https://github.com/Saissaken/koru
brew install --cask koru
```

Or download it from [GitHub releases](https://github.com/Saissaken/koru/releases/latest). The
[install guide](/koru/docs/install/) covers the first open and how updates work. Pick
**Stable** for tested builds or **Nightly** for every build in Settings › Updates.

If something breaks, or something is missing that you need,
[open an issue](https://github.com/Saissaken/koru/issues). This journal is where we will write
about what we build, how we measure it, and how Koru compares with other browsers, honestly.
