# Koru's privacy claims

Each claim is something you can check yourself. If one is ever wrong, it's a bug: report it as a
[security issue](../SECURITY.md). The full review behind these lines is
[audits/PRIVACY_AUDIT.md](audits/PRIVACY_AUDIT.md).

## What Koru never does

1. **No telemetry, analytics or usage pings.** Koru has no server of its own.
   *Check:* `scripts/privacy-check.py` fails the build on analytics and crash SDKs; watch Koru
   with Little Snitch or `nettop` and you'll see only the hosts below.
2. **No account, no sync server, no ads.**
3. **Nothing is sent while you type** in the address or command bar. Your search goes to the
   engine you chose when you press Return, and nowhere else.
   *Check:* type in ⌘T with a network monitor open.
4. **Crash reports stay on your Mac.** Sending one opens a GitHub issue form with the redacted
   report for you to read; nothing goes out unless you submit it.
   *Check:* `CrashReports.swift`; the report has no addresses, titles, paths or emails.

## What Koru contacts by itself

Only these, and only for the reason given ([security/allowed-hosts.txt](../security/allowed-hosts.txt),
enforced in CI):

| Host | Why | How often |
|---|---|---|
| `raw.githubusercontent.com`, `github.com` | update check and download | hourly check, version in the user agent, no system profile |
| `easylist.to` | ad and tracker filter lists | every 4 days while the ad blocker is on |
| `clients2.google.com` (Chrome Web Store), `googleusercontent.com` | newer versions of the extensions you installed from the store: their ids and versions, and the Chrome version Koru claims | once a day, only if you installed any from the store |
| `api.github.com`, or your feed's host | [live folders](features/live-folders.md): the GitHub login or feed address you typed, without cookies | every 30 minutes while Koru runs, only if you made a live folder |
| the site you visit | its icon | once per site, without cookies, with Safari's user agent; never saved from a private window |
| your search engine | your search | when you press Return |
| a page you asked Koru to watch | to see whether your condition is met | every 15 minutes to a day, as you chose (default hourly), only while Koru runs; with that profile's cookies, like a visit |

Also, through WebKit like Safari: Apple's Safe Browsing check of addresses (hash prefixes).

## The website

The claims above are about the app. The website, `saissaken.github.io/koru`, counts page views with
[Cloudflare Web Analytics](https://developers.cloudflare.com/web-analytics/), so we know which pages
get read. It sets no cookies and stores nothing in your browser. Cloudflare gets the page (it says
it doesn't log anything after a `?`), the page you came from, load times, and your browser, system and country; it
says it discards your IP address and doesn't follow you across sites.

*Check:* `website/src/lib/analytics.ts` is all the code that loads it. An ad blocker
may stop it, and the site works the same.

## What Koru does against tracking

5. **Third-party cookies are blocked and third-party storage is partitioned**, by WebKit's
   tracking prevention, which Koru keeps on (CI fails if the setting that turns it off appears).
6. **Ads and trackers are blocked** with EasyList and EasyPrivacy, on by default, off per site.
7. **Cookie banners are rejected** for you.
8. **Tracking parameters are removed from links** before they load: ad click ids (`fbclid`,
   `gclid`, `msclkid` and others) and campaign tags (`utm_*`).
   *Check:* open `https://example.com/?utm_source=x&fbclid=y`; the address shows `https://example.com/`.
9. **Global Privacy Control** is sent on macOS 27 and later.
   *Check:* `navigator.globalPrivacyControl` in the page inspector is `true`.
10. **Each profile has its own cookies and site data**, in its own WebKit store. Shared sign-ins
    copy cookies only for sites you add, and only into the agent profile.
11. **Your data stays in Koru's sandbox on your Mac**: history, tabs, permissions, downloads list.
    Clear history with `history.clear`, and cookies and website data (all, or one site) with
    `privacy.clearWebsiteData` or Settings › Websites.
12. **WebRTC can't show your IP address**, also with a VPN: every connection is relay-only unless
    you allow the site with `webRTC.allowForSite`.
    *Check:* `https://browserleaks.com/webrtc` shows no local and no public address.

## What Koru doesn't do yet

Honest gaps, tracked in [BACKLOG.md](BACKLOG.md):

- Global Privacy Control needs macOS 27; on older macOS it isn't sent.
- Fingerprinting protection (canvas and audio noise) is off by default, as it can break some sites:
  turn it on in Settings › Privacy or with `settings.fingerprintingProtection`. Koru looks like this
  Mac's Safari, which helps it blend in either way.
- No DNS-over-HTTPS of its own; DNS goes through macOS. WebKit has no resolver per profile.
- A profile's proxy doesn't carry HTTP/3, so it doesn't hide your address; a VPN does.
- Remote agents (ChatGPT) reach Koru through a Cloudflare tunnel you start; Cloudflare can see
  that traffic. Local agents (Claude Code, Codex) reach Koru on your Mac, with no tunnel; what they
  read still goes to their own provider, like any agent.
- Google is the default search engine; DuckDuckGo, Brave Search, Kagi, Startpage and Ecosia are one setting away.
