# Growth: being found and recommended

How Koru gets found by search engines and recommended by AI answer engines, who it is for, and
how we measure it. Same rule as the Journal: honest claims only, sources for every claim about
another browser, and say where Koru loses.

## Who Koru is for

In order of how ready they are to switch today:

1. **People leaving Arc.** Arc stops working on December 22, 2026. They want the sidebar,
   spaces and ⌘T, on a Mac, without an account. Koru imports their spaces, pinned tabs and
   sign-ins.
2. **Mac people who want a native, light browser that isn't Safari.** WebKit, battery, a Mac
   look, no Chromium.
3. **Privacy-minded people who don't want bloat.** No telemetry, no account, ad and cookie
   banner blocking built in, open source to check it.
4. **Keyboard-driven power users and developers.** Every action is a command: ⌘T, menus, the
   `koru` command line, profiles with their own cookies, split view.
5. **People who use AI agents.** Claude, Claude Code and Codex control Koru over MCP in their
   own background tabs.

What they search for, and what they ask AI assistants, is in
[growth/prompts.json](../growth/prompts.json): the same intents
drive the site's pages and the Journal.

## How engines pick sources (December 2026)

- **Google** (results, AI Overviews and AI Mode) uses its normal index. No special markup;
  structured data helps rich results. Google says it doesn't use `llms.txt`.
- **ChatGPT search and Copilot** draw heavily on Bing's index, so Bing Webmaster Tools and
  IndexNow matter as much as Google.
- **Claude, Perplexity** run their own crawlers and search partners.
- **What gets cited most:** pages that answer the exact question with facts and sources,
  comparison pages, Reddit, YouTube, Wikipedia and review or directory sites, and GitHub.
- `llms.txt` costs nothing and helps coding agents, but measured traffic from AI crawlers to it
  is tiny; don't expect ranking from it.

## What is done on the site

- Every page passes `website/scripts/seo-check.mjs` in CI: unique title and description,
  canonical, social image, structured data, one `h1`, image `alt`, working links, sitemap.
- Structured data: `Organization`, `WebSite`, `SoftwareApplication`, `FAQPage`, `BlogPosting`,
  `TechArticle`, `BreadcrumbList`.
- IndexNow after each deploy; sitemap, RSS and `llms.txt`.
- Honest one-against-one comparisons in the Journal (Arc, Zen, Safari, Dia, Chrome).

## Next

| What | Why | Needs |
|---|---|---|
| Verify the site in Google Search Console and Bing Webmaster Tools, submit the sitemap | Real impressions, clicks and positions; Bing's AI citation report | The owner's Google and Microsoft accounts |
| A custom domain | Own robots.txt, a Search Console domain property, a brand that doesn't depend on a shared host | About $10–20 a year |
| Listings on AlternativeTo (as an alternative to Arc, Safari and Orion), Product Hunt, MacUpdate | Directories are where answer engines look for alternatives | The owner's accounts |
| A Wikidata item for Koru | Feeds knowledge graphs; Wikipedia only after independent press | Nothing |
| Journal posts for each intent in the prompt set that has no page yet | Pages that answer the exact question get cited | Nothing |
| Posts where people ask (r/macapps, r/browsers, Hacker News), only when there is something real to show | Reddit is among the most cited sources | The owner's accounts; never astroturf |

## Measuring

[growth/README.md](../growth/README.md): every Monday, the same
frozen questions to Claude, ChatGPT, Perplexity and Gemini, scored the same way, with
intervals so noise isn't read as progress.
