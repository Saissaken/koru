---
title: "A year of new browsers: Mac in 2026"
description: "Arc shut down, ChatGPT Atlas was retired, and new options arrived. A calm look at 2026, and what to check before you move into a browser."
date: 2026-12-27
author: The Koru team
tags: [timely, browsers, mac, arc, ai]
draft: false
faq:
  - q: Which AI browsers for Mac keep working after ChatGPT Atlas shut down?
    a: Two we can point to are Dia, which Arc now offers as a download, and Comet from Perplexity, which urged Chrome users to switch on December 3, 2026. This isn't a full list, and it isn't a promise about how long either will last.
  - q: Can I still export my data from Arc?
    a: ITdaily reports that export is no longer possible now that Arc has shut down. Don't delete Arc's data folder. Koru's import reads Arc's files on disk, but we haven't tested it on a Mac after the shutdown.
  - q: What should I check before moving into a new browser?
    a: Check what you can take out before you put things in. Look for an export, open the file it makes, and note what it leaves behind, such as sign-ins and cookies.
  - q: Does open source mean a browser will keep going?
    a: No. It means the code stays available for others to build. A project can still stop, and that includes Koru.
---

In 2026, Mac users saw Arc [shut down](https://itdaily.com/news/software/arc-browser-shuts-down-data-erased) and OpenAI [retire ChatGPT Atlas](https://techcrunch.com/2026/07/09/openai-is-shutting-down-atlas-but-its-ai-browser-ambitions-are-still-growing/), its Mac browser. AI agents reached further into browsing, Safari gained vertical tabs, and Ladybird, a browser with its own engine, arrived in alpha.

It's a quiet Sunday, a good time to look back.

## What happened to Mac browsers in 2026?

| Date | What happened |
|---|---|
| July 1 | WebKit announced a Safari MCP server |
| July 9 | OpenAI said it was sunsetting Atlas |
| October 22 | The Browser Company announced Arc's end |
| November 23 | Ladybird went into alpha on macOS |
| December 3 | Perplexity urged Chrome users to switch to Comet |
| December 14 | macOS 27.3 brought vertical tabs to Safari |
| December 22 | Arc shut down |

## Two goodbyes

Atlas launched in October 2025. In July, OpenAI said its agent features would [move to the ChatGPT desktop app and a Chrome extension](https://techcrunch.com/2026/07/09/openai-is-shutting-down-atlas-but-its-ai-browser-ambitions-are-still-growing/). The shutdown was [set for August 9](https://www.macrumors.com/2026/07/10/openais-chatgpt-atlas-browser-shutting-down/).

Arc's notice came in October: it would [stop working entirely on Mac and Windows on December 22](https://techcrunch.com/2026/10/22/arc-browser-sunsets-december-22-as-the-browser-company-doubles-down-on-dia/). The Browser Company cited security: "Keeping a browser secure takes constant, dedicated work that is only increasing in the age of AI." Its CEO had said earlier that Arc can't be meaningfully open-sourced without also open-sourcing ADK, the kit that also powers Dia.

Arc now [opens to a thank-you message and a button to download Dia](https://itdaily.com/news/software/arc-browser-shuts-down-data-erased), ITdaily reports. It also says export is no longer possible, and that linked personal data is erased within 30 days. Our note on [Arc's last day](/koru/journal/arc-last-day/) shows how to back up Arc's data folder, which is still worth doing.

## New arrivals and new features

WebKit's [Safari MCP server](https://webkit.org/blog/18136/introducing-the-safari-mcp-server-for-web-developers/) is for web developers, in Safari 27 and Safari Technology Preview 247. It lets an agent see how a page renders in a Safari window, including the DOM, network, screenshots, and console. It runs locally and can't access AutoFill data or your other Safari browsing.

On December 3, Perplexity asked Chrome users to switch to Comet, after quiet months for the desktop version, [PiunikaWeb reports](https://piunikaweb.com/2026/12/03/after-going-quiet-comet-perplexity-ditch-chrome/). Its desktop changelog page went away after July 20. Perplexity's own post warned that "no current defense stops every prompt injection, so keep agent tasks away from your most sensitive accounts." That's sound advice for any agent.

[macOS 27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/) added vertical tabs to Safari, from the View menu, along with Adaptive Dark Mode and Siri organizing and closing tabs. If the sidebar is what you miss, read [Safari's vertical tabs for Arc users](/koru/journal/safari-vertical-tabs-arc/).

[Ladybird](https://ladybird.org/newsletter/2026-11-30) went into alpha for macOS and Linux, with about 10,000 daily users by its auto-update checks. It's still an alpha: service workers can't run yet, and some processes aren't sandboxed.

## What to check before you move in

The lesson we take from this year: check what you can take out before you put things in. It takes a few minutes with any browser.

1. **Find the export.** Make two or three test tabs and a favorite, then export them.
2. **Open the file.** Can another browser read it? A common format, such as bookmarks HTML, travels better than a custom one.
3. **List what's left behind.** Look for passwords, passkeys, cookies, history, and extensions.
4. **Keep passwords portable.** Know where they live and how to get them out.
5. **Repeat now and then.** An export helps only if you made it while you still could.
6. **Limit agents.** Give them only the tabs and accounts a task needs.

## Where Koru stands

Koru is new this month. It's an open-source (Apache 2.0) browser for Mac only, [built on WebKit](/koru/journal/why-koru-uses-webkit/), with no account and no telemetry. Agents such as Claude connect over MCP and work only in their own tabs or ones you share. On-device AI through Apple Intelligence is optional.

For Arc users, Koru reads Arc's files on disk, so Arc doesn't need to open. We haven't tested that on a Mac after the shutdown. The [import guide](/koru/journal/leaving-arc/) has the steps.

Now the limits, starting with the way out:

- Profile export (`profiles.export`) saves tabs, favorites, and the profile's name to a JSON file you can open in any text editor.
- Sign-ins and cookies aren't in that file.
- There's no bookmarks HTML export, so other browsers can't read it directly.
- There's no sync and there are no passkeys.
- Downloads are signed ad hoc, so macOS warns you on first open.

Koru is young and could stop too. Open source doesn't guarantee that a project continues. It means the code stays available for others to build.

If Koru isn't a fit, our list of [Arc alternatives for Mac](/koru/journal/arc-alternatives-mac/) has other places to look.

## Sources

- [WebKit: Introducing the Safari MCP server for web developers](https://webkit.org/blog/18136/introducing-the-safari-mcp-server-for-web-developers/)
- [TechCrunch: OpenAI is shutting down Atlas](https://techcrunch.com/2026/07/09/openai-is-shutting-down-atlas-but-its-ai-browser-ambitions-are-still-growing/)
- [MacRumors: ChatGPT Atlas browser shutting down](https://www.macrumors.com/2026/07/10/openais-chatgpt-atlas-browser-shutting-down/)
- [TechCrunch: Arc browser sunsets December 22](https://techcrunch.com/2026/10/22/arc-browser-sunsets-december-22-as-the-browser-company-doubles-down-on-dia/)
- [ITdaily: Arc browser shuts down, data erased](https://itdaily.com/news/software/arc-browser-shuts-down-data-erased)
- [Ladybird: newsletter, November 30, 2026](https://ladybird.org/newsletter/2026-11-30)
- [PiunikaWeb: after going quiet, Comet](https://piunikaweb.com/2026/12/03/after-going-quiet-comet-perplexity-ditch-chrome/)
- [9to5Mac: Apple releases macOS 27.3](https://9to5mac.com/2026/12/14/apple-releases-macos-27-3-golden-gate-heres-everything-new/)

Before you move anything in, export one test tab and open the file.
