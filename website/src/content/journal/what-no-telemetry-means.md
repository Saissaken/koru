---
title: "What no telemetry means in Koru, and how to check it"
description: "Which hosts Koru contacts by itself, what it never sends, and three ways to check it on your own Mac."
date: 2026-12-30
author: The Koru team
tags: [timely, privacy, telemetry, mac]
draft: false
faq:
  - q: "Which Mac browser has no telemetry and needs no account?"
    a: "Koru is one. It has no telemetry, analytics, or usage pings, and no account. It still makes some network requests of its own, such as update checks and ad filter list downloads."
  - q: "Does no telemetry mean Koru makes no connections?"
    a: "No. Koru contacts a short list of hosts to do jobs such as updating itself, and any server you connect to sees your IP address."
  - q: "Are crash reports sent automatically?"
    a: "No. They stay on your Mac. Sending one opens a GitHub issue form with the report, and nothing goes out unless you submit it."
  - q: "How can I check what Koru connects to?"
    a: "Watch it with a network monitor such as Little Snitch or nettop, read the list of allowed hosts in the code, and run the privacy check script in a copy of the repository."
---

Koru is a Mac browser with no telemetry, analytics, or usage pings, and it needs no account. It still makes some network requests of its own, such as checking for updates and downloading ad filter lists. They are listed below, with ways to check them yourself.

## What is telemetry, and what does Koru not send?

Telemetry is data an app sends back to its maker about how it runs and how you use it: which features you click, how long things take, what broke.

Koru sends none of that. It has no server of its own, no account, no sync server, and no ads. Nothing is sent while you type in the address or command bar. Your search goes to the engine you chose when you press Return.

## What does Koru connect to by itself?

No telemetry does not mean no connections. Any server you connect to sees your IP address, including the ones in this table. Pages you open are not listed: they make their own requests.

| Host | Why | When |
|---|---|---|
| `raw.githubusercontent.com`, `github.com` | Update check and download. Koru's version is in the user agent, with no system profile | Checks hourly |
| `easylist.to` | Ad and tracker filter lists | Every 4 days while the ad blocker is on |
| The site you visit | Its icon, without cookies | Once per site; never saved from a private window |
| `clients2.google.com`, `googleusercontent.com` | Chrome Web Store updates. Sends the ids and versions of extensions from the store and the Chrome version Koru claims | Once a day, only if you installed extensions from the store |
| `api.github.com`, or your feed's host | Live folders. Sends no cookies, only the GitHub login or feed address you typed | Every 30 minutes while Koru runs, longer after a failed check, only if you made a live folder |
| A page you asked Koru to watch | To see whether your condition is met, with that profile's cookies | Every 15 minutes to a day (default hourly), while Koru runs |
| Apple's Safe Browsing | Address checks using hash prefixes, through WebKit, as in Safari | As you browse |
| Your search engine | Your search | When you press Return |

## Where do crash reports go?

They stay on your Mac. Koru keeps the last 20, with versions, the kind of failure, and the call stack. They hold no addresses, page titles, file paths, or emails.

To send one, press ⌘T and run Report a Crash (`diagnostics.share`). Koru opens a GitHub issue form filled in with that report. You read it, and nothing goes out unless you submit it.

## How can you check it yourself?

### 1. Watch the network

Use a network monitor such as Little Snitch, or the `nettop` tool built into macOS. In Terminal, run:

```sh
nettop
```

Look for Koru, and also for `com.apple.WebKit.Networking`. WebKit loads pages in these separate processes, so watching Koru alone misses traffic. Names may be cut off, and you may see addresses instead of host names.

Other apps that use WebKit have processes with the same name, so quit Safari and other such apps first. Pages you have open, including restored tabs, make their own requests.

### 2. Read the list of hosts

[`security/allowed-hosts.txt`](https://github.com/Saissaken/koru/blob/main/security/allowed-hosts.txt) names the hosts that shipping code may contact by itself, with a reason for each. It also covers search engines and built-in search shortcuts, which are used only when you search.

### 3. Run the privacy check

In a copy of the repository:

```sh
git clone https://github.com/Saissaken/koru.git
cd koru
python3 scripts/privacy-check.py
```

The check runs on every change. Among other rules, it fails if the app's Swift code or project file has a web address on a host that is not on the list, or if it finds the name of a known analytics or crash SDK.

It does not prove what the app does on the network. It reads source text and does not watch traffic. It can miss an address that is built while the app runs, a tracker whose name is not on its list, or what happens inside a dependency. That is why the first check matters.

## Is the website the same?

No. The website is different from the app. It counts page views with [Cloudflare Web Analytics](https://developers.cloudflare.com/web-analytics/), with no cookies and nothing stored in your browser. Cloudflare gets the page, the page you came from, load times, and your browser, system, and country. It says it discards your IP address and does not follow you across sites.

## What are the limits?

- Google is the default search engine. DuckDuckGo, Brave Search, Kagi, Startpage, and Ecosia are one setting away.
- Sites you visit still track what they can. Koru blocks ads, trackers, and third-party cookies, but that does not stop everything.
- Fingerprinting protection is off by default, since it can break some sites. Turn it on in Settings › Privacy.
- DNS goes through macOS. Koru has no DNS-over-HTTPS of its own.
- Agents you connect send what they read to their own provider.
- Extensions you install do their own thing, including their own network requests.

## How do other browsers handle usage data?

Other browsers document their switches too. Mozilla says Firefox [collects technical and interaction data](https://support.mozilla.org/en-US/kb/technical-and-interaction-data), not including your browsing history or search queries, and you can turn it off under Firefox data collection and use. A separate daily active users ping has its own setting. In Chrome on a computer, the switch for [automatic reports](https://support.google.com/chrome/answer/96817) is called Help improve Chrome's features and performance, under Google services.

## Sources

- Koru: [privacy claims](https://github.com/Saissaken/koru/blob/main/docs/PRIVACY.md), [allowed hosts](https://github.com/Saissaken/koru/blob/main/security/allowed-hosts.txt), and [privacy check](https://github.com/Saissaken/koru/blob/main/scripts/privacy-check.py)
- Koru features: [crash reports](https://github.com/Saissaken/koru/blob/main/docs/features/crash-reports.md), [extensions](https://github.com/Saissaken/koru/blob/main/docs/features/extensions.md), [live folders](https://github.com/Saissaken/koru/blob/main/docs/features/live-folders.md), [updates](https://github.com/Saissaken/koru/blob/main/docs/features/updates.md), and [watch a page](https://github.com/Saissaken/koru/blob/main/docs/features/watch-page.md)
- Mozilla: [technical and interaction data](https://support.mozilla.org/en-US/kb/technical-and-interaction-data)
- Google: [Chrome usage statistics and crash reports](https://support.google.com/chrome/answer/96817)

## Next

Open Terminal, run `nettop`, and watch what your browser does while you leave it alone.
