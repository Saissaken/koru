---
title: "Koru vs Dia: an honest comparison"
description: Dia builds an AI assistant into the browser. Koru keeps its AI on your Mac and lets your own agents drive it over MCP. Privacy, price and more.
date: 2026-12-16
updated: 2026-12-25
author: The Koru team
tags: [comparison, dia, ai, agents, mac, browsers]
draft: false
compare: dia
faq:
  - q: "What is the main difference between Koru and Dia?"
    a: "Where the AI lives. Dia, from The Browser Company, now part of Atlassian, is a Chromium browser with an AI assistant built in. Koru is a WebKit browser with optional page summaries, translation and questions that run on Apple's on-device model. For more, agents you already use, like Claude, Codex or ChatGPT, connect over MCP and run Koru's commands."
  - q: "Is Dia free?"
    a: "Dia is free with limits on AI use. Dia Pro costs 20 US dollars a month for unlimited AI chat. Koru is free and open source, with no paid plan."
  - q: "Does Koru send my browsing to an AI service?"
    a: "Not by itself. Koru has no server of its own, and its optional AI commands use Apple's model on your Mac. If you connect an agent, what it reads, such as pages it opens or history it searches, goes to that agent's service. You can pause it at any time, and give it a profile of its own so it never sees your sign-ins."
  - q: "Can I move from Arc to Dia or to Koru?"
    a: "The Browser Company says passwords, bookmarks, extensions and history transfer from Arc to Dia. Koru imports Arc spaces, pinned tabs, folders, history, bookmarks and sign-ins: press ⌘T and choose Import from Arc."
  - q: "Is Koru faster than Dia?"
    a: "We don't know yet. Dia is in our weekly benchmark, but it hasn't installed on the test Mac so far. We won't claim anything until it does, and this post will be updated with the results."
---

Dia and Koru both think AI will change how people use a browser, and they take opposite paths.
Dia, from The Browser Company, now owned by Atlassian, builds an AI assistant into a Chromium
browser: you chat with it about your tabs from the address bar. Koru has a few optional AI
commands that run on your Mac with Apple Intelligence, and no chat assistant of its own. It is a
WebKit browser where every action is a command, and agents you already use, like Claude, Codex or
ChatGPT, connect over MCP and run those commands in their own tabs. If you want
a full assistant built in, Dia fits. If you want to choose your own agent and keep it on a leash, Koru fits.

## The short verdict

**Choose Koru if** you want any built-in AI to stay on your Mac, want to connect the agent you
already use, need no account, and want open source code and a native Mac app.

**Choose Dia if** you want an AI assistant built into the browser, need password autofill today, use Windows too, or are moving from Arc and want the import its maker
built.

## At a glance

| | Koru | Dia |
|---|---|---|
| Engine | WebKit, the system engine of macOS | Chromium |
| Platforms | Mac (macOS 15.4 or later) | Mac (macOS 14 or later, Apple silicon); Windows in an early build |
| Extensions | Chrome extensions from the Chrome Web Store, through WebKit, with automatic updates | Chrome Web Store extensions install and run |
| DRM video | FairPlay through WebKit; Netflix often fails | Not checked for this post |
| Passwords and passkeys | Not yet; needs an Apple Developer ID | Saved passwords, imported from Arc |
| Privacy | No telemetry, no account, no server of its own | Collects pages visited and assistant chats to provide Dia, plus usage and device data |
| AI and agents | Optional, on-device with Apple Intelligence; Claude, Codex and ChatGPT connect over MCP | Built-in assistant: chat about tabs, Skills, optional history context |
| Price and source | Free, open source (Apache 2.0) | Free with AI limits; Pro 20 US dollars a month; proprietary |
| Status | Early, new builds most days | Public on Mac since October 2025; owned by Atlassian |

## Where Koru is ahead

**Your agent, your rules.** Claude, Claude Code and Codex connect
from Settings, and ChatGPT through a temporary tunnel you start. Agents work in their own
background tabs, marked ✦, so your tab never changes under you. **Follow** shows what an agent
does, live, and **Stop** pauses it. You can give agents a profile of their own, so their
cookies and sign-ins stay apart from yours, and share sign-ins for only the sites you pick.
Agents never see what a password field holds.

**Less data leaves your Mac.** Dia's privacy policy lists the pages you visit in Dia and your
chats with its assistant as data it processes, along with usage and device data, and says it
may use content to improve Dia unless you opt out. Koru has no telemetry, no account and no
server of its own. By itself it connects only to GitHub for updates, to the ad blocker's filter
list site when the blocker is on, to your
search engine when you search, and to the sites you visit for
their icons. The [full list](https://github.com/Saissaken/koru/blob/main/docs/PRIVACY.md) is public. If you connect an
agent, what it reads goes to that agent's provider, under that provider's terms.

**On-device AI, only when asked.** On macOS 26 with Apple Intelligence, ⌘T can summarize or
translate a page and answer questions about it. Apple's model does the work on your Mac, and you
can turn it off.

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
  read, without connecting anything. Koru's own AI works on
  one page at a time and needs macOS 26, Apple silicon and Apple Intelligence. For anything more
  you connect an agent app of your own.
- **Arc's best ideas, kept.** The Browser Company says Profiles, optional vertical tabs and
  pinned tab groups are in Dia and free, and that passwords, bookmarks, extensions and history
  transfer from Arc. Koru imports Arc spaces, pinned tabs, folders, history, bookmarks and
  sign-ins, but not passwords or extensions.
- **Extensions.** Chrome Web Store extensions install in both. Koru runs them through WebKit,
  so some don't work, and none can talk to a password manager's Mac app.
- **Passwords.** Dia keeps saved passwords. Koru can't fill from Apple Passwords or use passkeys
  until the project has an Apple Developer ID.
- **Windows and sync.** Dia has an early Windows build and syncs between Mac and Windows. Koru is
  Mac only, with no sync.
- **Maturity.** Koru is young, and builds are signed ad hoc, so macOS warns the first time you open a downloaded copy.

## Benchmarks

Dia is in our weekly benchmark, but in the December 2026 runs its download from Homebrew failed
on the test Mac, so we have no numbers for it yet. We make no speed claims until we do. The [benchmarks page](/koru/docs/browser-benchmarks/) has every browser we test, the method, and a new run every week.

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
