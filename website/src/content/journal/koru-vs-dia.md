---
title: "Koru vs Dia: an honest comparison"
description: Dia builds an AI assistant into the browser. Koru has none and lets your own agents drive it over MCP. How they compare on privacy, price and more.
date: 2026-12-16
updated: 2026-12-18
author: The Koru team
tags: [comparison, dia, ai, agents, mac, browsers]
draft: false
compare: dia
faq:
  - q: "What is the main difference between Koru and Dia?"
    a: "Where the AI lives. Dia, from The Browser Company, now part of Atlassian, is a Chromium browser with an AI assistant built in. Koru is a WebKit browser with no AI inside; instead, agents you already use, like Claude, Codex or ChatGPT, connect to it over MCP and run the same commands you do."
  - q: "Is Dia free?"
    a: "Dia is free with limits on AI use. Dia Pro costs 20 US dollars a month for unlimited AI chat. Koru is free and open source, with no paid plan."
  - q: "Does Koru send my browsing to an AI service?"
    a: "Not by itself. Koru has no AI model and no server of its own. If you connect an agent, what it reads, such as pages it opens or history it searches, goes to that agent's service. You can pause it at any time, and give it a profile of its own so it never sees your sign-ins."
  - q: "Can I move from Arc to Dia or to Koru?"
    a: "The Browser Company says passwords, bookmarks, extensions and history transfer from Arc to Dia. Koru imports Arc spaces, pinned tabs, folders, history, bookmarks and sign-ins: press ⌘T and choose Import from Arc."
  - q: "Is Koru faster than Dia?"
    a: "We don't know yet, and we won't claim it until we measure it. Head-to-head benchmarks against Dia are coming, and this post will be updated with the results."
---

Dia and Koru both think AI will change how people use a browser, and they take opposite paths.
Dia, from The Browser Company, now owned by Atlassian, builds an AI assistant into a Chromium
browser: you chat with it about your tabs from the address bar. Koru has no AI inside. It is a
WebKit browser where every action is a command, and agents you already use, like Claude, Codex or
ChatGPT, connect over MCP and run those commands in their own tabs. If you want an assistant
built in, Dia fits. If you want to choose your own agent and keep it on a leash, Koru fits.

## The short verdict

**Choose Koru if** you want no AI inside the browser, want to connect the agent you already
use, need no account, and want open source code and a native Mac app.

**Choose Dia if** you want an AI assistant built into the browser, need password manager extensions or
password autofill today, use Windows too, or are moving from Arc and want the import its maker
built.

## At a glance

| | Koru | Dia |
|---|---|---|
| Engine | WebKit, the system engine of macOS | Chromium |
| Platforms | Mac (macOS 15.4 or later) | Mac (macOS 14 or later, Apple silicon); Windows in an early build |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit; no automatic updates yet | Chrome Web Store extensions install and run |
| DRM video | FairPlay through WebKit; Netflix often fails | Not checked for this post |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Saved passwords, imported from Arc |
| Privacy | No telemetry, no account, no server of its own | Collects pages visited and assistant chats to provide Dia, plus usage and device data |
| AI and agents | No built-in AI; Claude, Codex and ChatGPT connect over MCP | Built-in assistant: chat about tabs, Skills, optional history context |
| Price and source | Free, open source (Apache 2.0) | Free with AI limits; Pro 20 US dollars a month; proprietary |
| Status | Early, new builds most days | Public on Mac since October 2025; owned by Atlassian |

## Where Koru is ahead

**Your agent, your rules.** Koru has no AI model inside it. Claude, Claude Code and Codex connect
from Settings, and ChatGPT through a temporary tunnel you start. Agents work in their own
background tabs, marked ✦, so your tab never changes under you. **Follow** shows what an agent
does, live, and **Stop** pauses it. You can give agents a profile of their own, so their
cookies and sign-ins stay apart from yours, and share sign-ins for only the sites you pick.
Agents never see what a password field holds.

**Less data leaves your Mac.** Dia's privacy policy lists the pages you visit in Dia and your
chats with its assistant as data it processes, along with usage and device data, and says it
may use content to improve Dia unless you opt out. Koru has no telemetry, no account and no
server of its own. By itself it connects only to GitHub for updates, to the ad blocker's filter
list site when the blocker is on, and to your search engine when you search. If you connect an
agent, what it reads goes to that agent's provider, under that provider's terms.

**One list of commands.** Agents run the same commands you do, and nothing outside that list.
A few, like changing what's on your screen or opening downloaded files, stay yours alone. The ⌘T bar, menus, shortcuts, the `koru` command line and MCP all run the same
commands, which makes what an agent can do easy to read and limit.

**Free and open.** Koru has no paid plan and its code is public. Dia is free with limits on AI
use, and Dia Pro costs 20 US dollars a month.

**Native.** Koru is written in Swift on the WebKit that ships with macOS, and runs on macOS 15.4
or later.

## Where Dia is ahead

Dia comes from the team that made Arc, and today it does a lot Koru doesn't.

- **An assistant built in.** Ask about your open tabs, summarize files and draft from what you
  read, without connecting anything. Koru needs an agent app of your own.
- **Arc's best ideas, kept.** The Browser Company says Profiles, optional vertical tabs and
  pinned tab groups are in Dia and free, and that passwords, bookmarks, extensions and history
  transfer from Arc. Koru imports Arc spaces, pinned tabs, folders, history, bookmarks and
  sign-ins, but not passwords or extensions.
- **Extensions.** Chrome Web Store extensions install in both. Koru runs them through WebKit,
  without automatic updates or password managers' desktop apps yet.
- **Passwords.** Dia keeps saved passwords. Koru can't fill from Apple Passwords or use passkeys
  until the project has an Apple Developer ID.
- **Windows and sync.** Dia has an early Windows build and syncs between Mac and Windows. Koru is
  Mac only, with no sync.
- **Maturity.** Koru is young, and builds are signed ad hoc, so macOS warns the first time you open a downloaded copy.

## Benchmarks

We haven't measured Koru against Dia yet, so we make no speed claims here. Head-to-head
benchmarks against Dia, Safari, Chrome and Zen, with standard suites like Speedometer, are
coming. We will publish the results here and update this post, including the ones Koru loses.
Until then, Koru's own numbers are on the [benchmarks page](/koru/docs/benchmarks/).

## Sources

- [TechCrunch: The Browser Company launches its AI-first browser, Dia, in beta](https://techcrunch.com/2025/06/11/the-browser-company-launches-its-ai-first-browser-dia-in-beta)
- [MacRumors: AI browser Dia launches publicly on Mac](https://www.macrumors.com/2025/10/09/ai-browser-dia-launches-publicly-on-mac/)
- [TechCrunch: The Browser Company launches a 20 dollar monthly subscription for Dia](https://techcrunch.com/2025/08/06/the-browser-company-launches-a-20-monthly-subscription-for-its-ai-powered-browser)
- [Dia privacy policy](https://www.diabrowser.com/privacy)
- [Business Wire: Atlassian completes acquisition of The Browser Company of New York](https://www.businesswire.com/news/home/20251021473486/en/Atlassian-Completes-Acquisition-of-The-Browser-Company-of-New-York)
- [PiunikaWeb: Dia browser launches on Windows](https://piunikaweb.com/2026/10/07/dia-browser-windows-launch/)
- [WindowsForum: Dia 1.3 for Windows adds Mac sync](https://windowsforum.com/news/dia-1-3-for-windows-adds-mac-sync-as-arc-shutdown-nears-migration-guide.449711/)
- [SuperchargeBrowser: Dia browser and Chrome extensions](https://www.superchargebrowser.com/library/dia-browser-vs-chrome-extensions/)
- [9to5Mac: Arc browser gets a sunset date](https://9to5mac.com/2026/10/22/arc-browser-gets-a-sunset-date-and-users-have-two-months-to-move-on/)
