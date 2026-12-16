# Web compatibility: which browser Koru is

Koru draws pages with **WebKit, the engine of Safari**, the copy that ships with macOS. Engine
updates and security fixes arrive with macOS updates. That is why sites see Koru as Safari.

## What sites see

By default the user agent is exactly Safari's on this Mac:

```
Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.2 Safari/605.1.15
```

- `Version/…` is the Safari version installed on the Mac (read from Safari's bundle), or, if the
  sandbox can't read it, the one that ships with the macOS version (macOS 15.x → Safari 18.x,
  macOS 26 and later → the same number). Before, Koru always said 18.4 and looked outdated.
- `10_15_7` is frozen by every Mac browser on purpose; it isn't the real macOS version.
- `navigator.vendor` is "Apple Computer, Inc.", like Safari.
- DRM (Netflix, Spotify, Apple TV) uses FairPlay through EME, which WebKit gives every app,
  not only Safari; Orion, another WebKit browser, plays Netflix the same way. Those sites check
  the user agent and only offer FairPlay to Safari, so keep them on Safari. The smoke test
  reports whether `com.apple.fps` is available.

## Presenting as Chrome or Firefox

Some sites only let in browsers they know or check for Chrome. Koru can present as the latest
Chrome, Firefox or Edge:

- everywhere: Settings › General › Browser identity, or ⌘T "Present as Chrome Everywhere"
  (`userAgent.set`);
- on one site and its subdomains: ⌘T "Present as Chrome on example.com" (`userAgent.setForSite`).
  `identity: default` removes the site's choice.

The version is counted from a known release on the four-week release calendar of Chrome, Edge and
Firefox, without contacting any server, and rounds down so it never claims a version that
isn't out. Only the user agent changes: the engine is still WebKit, so a site that tests
features rather than names behaves the same. `userAgent.status` shows what the current site sees.

Sign-in and bot-check pages stay Safari even when Koru presents as Chrome everywhere or on a
parent domain: Google, Microsoft and Apple sign-in, and Cloudflare's checks
(`UserAgentRules.signInHosts`). A Chrome user agent on WebKit doesn't match the rest of what
the engine sends, and those pages answer with "This browser may not be secure" or an endless
check. A rule for that exact host still wins.

The full audit of what works and what doesn't, site by site and feature by feature, is in
[audits/COMPAT_AUDIT.md](audits/COMPAT_AUDIT.md).

Code: `BrowserCore/UserAgent.swift` (strings, versions, rules, tested on Linux),
`WebEngine/WebEngine.swift` (current Safari, rules in use), `PageController` (applies the
user agent per navigation; a fresh load restarts with the new one so the first request carries it).

## When a page can't load

`BrowserCore/ErrorPage.swift` classifies WebKit and network errors; `PageController` shows a
native error page with `loadSimulatedRequest`, so the address bar keeps the address and Reload
or Try Again loads it for real. Covered: offline, site not found, can't connect, timed out,
invalid certificate, bad address, redirect loop, an error status with an empty page, and a web
process that keeps crashing. Cancelled loads and downloads are not errors. `PageState.failure`
(and so agents) know which error is on screen.
