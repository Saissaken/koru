# Privacy audit

Koru 41 (main at `4e68867`), 16 December 2026. Done the way an outside privacy reviewer (EFF's
Cover Your Tracks, PrivacyTests.org, or a competitor like Brave or DuckDuckGo) would: read every
place the shipping code reaches the network or the disk, compare the engine's defaults with what
Safari, Brave and Firefox do, and write down only what the code shows. Things that need a real
Mac to confirm are marked **not verified**.

The public, short version of what Koru promises is [PRIVACY.md](../PRIVACY.md). Every line there
points back to a section here.

Open PRs that change the picture: #36 (private window, HTTPS first), #42 (Chrome extensions, which
contact the Chrome Web Store). Their parts are reviewed below as "arrives with #NN".

## 1. Findings, by severity

| ID | Severity | Finding | Status |
|---|---|---|---|
| PA-01 | High | Site icons are fetched outside WebKit with `URLSession.shared`: a CFNetwork user agent that isn't the Safari one pages see, a disk HTTP cache shared by every profile, `Caches/Favicons/<host>` shared by every profile and kept after History › Clear. With a private window (#36) it would write the hosts you visit privately to disk. | Fixed (PR "Tracking protection") |
| PA-02 | High | There is no way to clear cookies, site data or the cache. `history.clear` only empties History.json. | Fixed (PR "Tracking protection"): `privacy.clearWebsiteData` |
| PA-03 | Medium | Links keep tracking parameters (`utm_*`, `fbclid`, `gclid`, `msclkid`...). WebKit filters some link decoration when tracking prevention is on, but which list a third-party app gets is not documented (**not verified**). | Fixed (PR "Tracking protection") |
| PA-04 | Medium | No Global Privacy Control (`Sec-GPC: 1`). WebKit has a public switch from macOS 27. | Fixed on macOS 27+ (PR "Tracking protection") |
| PA-05 | Medium | No fingerprinting protection beyond WebKit's defaults. Safari's Advanced Tracking and Fingerprinting Protection (canvas and audio noise, network privacy) is reachable only through private API (`_networkConnectionIntegrityPolicy`). | Fixed as a setting, off by default: `settings.fingerprintingProtection` (P-1) |
| PA-06 | Medium | Remote agents (ChatGPT over a Cloudflare quick tunnel) send page contents through Cloudflare, which ends TLS. It is off by default, needs a secret in the address and expires, but Settings didn't say Cloudflare can read the traffic. | Fixed: Settings › Agents says it while remote access is on |
| PA-07 | Medium | HTTP pages: WebKit upgrades only its list of known HTTPS sites. HTTPS first arrives with #36 (Koru's own upgrade with fallback). WebKit's public `preferredHTTPSNavigationPolicy` (macOS 15.2+) could replace the custom code. | Fixed: HTTPS first (`HTTPSUpgrade`, `settings.httpsUpgrade`) |
| PA-08 | Low | `security/allowed-hosts.txt` said Koru fetches Google search suggestions. It doesn't: nothing is sent while you type. | Fixed in this PR |
| PA-09 | Low | Tracking prevention (ITP) is on only because Info.plist lacks `NSCrossWebsiteTrackingUsageDescription`; on macOS adding that key turns it off for the whole app. Nothing checked it. | Fixed in this PR (privacy check fails on it) |
| PA-10 | Low | Nothing checked at runtime that tracking prevention is really on. | Fixed: the smoke test (area `trackingPrevention`) reads it from the profile's and a private data store (WebKit SPI, debug builds only) |
| PA-11 | Low | Default search engine is Google. Brave, DuckDuckGo and Firefox's private mode default to a private engine. | Partly fixed: DuckDuckGo, Brave Search, Kagi, Startpage and Ecosia in Settings › General (P-2); Google stays the default |
| PA-12 | Low | WebRTC follows WebKit: no local IP until a site gets camera or microphone, but the public IP is visible to any page through STUN, as in every browser. Since WebRTC IP protection, every connection is relay-only unless you allow the site. | Fixed: WebRTC IP protection |
| PA-13 | Low | DNS goes through the system resolver. Koru has no DNS-over-HTTPS of its own; WebKit has no API for it. | Documented; proposal P-4 |
| PA-14 | Info | Update checks go to `raw.githubusercontent.com` every hour with the app's version in the user agent. GitHub sees your IP and Koru version 24 times a day. No system profile is sent (`SUEnableSystemProfiling` is unset). | Documented |
| PA-15 | Info | Profile data (history, tabs, permissions, downloads list) is plain JSON inside the app's sandbox container. It relies on FileVault, like Safari's own files. | Documented |

## 2. What Koru contacts by itself

Everything below happens without a page asking for it. Pages you open, and what they load, are
yours. `scripts/privacy-check.py` fails the build when code names a host that isn't in
`security/allowed-hosts.txt`.

| What | Host | When | What it sends | Code |
|---|---|---|---|---|
| Update check | `raw.githubusercontent.com` (appcast branch) | at launch and every hour (`SUScheduledCheckInterval` 3600) | IP, `Koru/<version> Sparkle/<version>` user agent. Updates are verified with EdDSA before install. | `project.yml`, `Updater.swift` |
| Update download | `github.com` (releases) | when an update exists | IP | Sparkle |
| Release notes link | `github.com` | only when you open it | | `BrowserModel+WhatsNew.swift`; the notes shown in the sidebar are bundled, not fetched |
| Filter lists | `easylist.to` (EasyList, EasyPrivacy) | first launch, then every 4 days, while the ad blocker is on (default on) | IP, user agent `Koru` | `AdBlockFeature.swift` |
| Site icons | the site you opened | once per site, cached on disk | Before PR "Tracking protection": CFNetwork user agent, shared cache. After: Safari's user agent, no cookies, no shared cache, nothing kept from private windows | `FaviconStore.swift` |
| Search | the engine you chose (Google by default, or DuckDuckGo, Brave Search, Kagi, Startpage, Ecosia) | only when you press Return | the query, as a normal page load | `SearchEngine.swift` |
| Search shortcuts | the site of the keyword you typed ("yt cats": YouTube) | only when you press Return | the query, as a normal page load | `SearchShortcuts.swift` |
| Safe Browsing | Apple's Safe Browsing service (through WebKit) | while pages load | hash prefixes of addresses, as Safari does (**not verified** which provider macOS uses for third-party apps) | `isFraudulentWebsiteWarningEnabled` in `WebEngine.swift` |
| Crash reports | none | never by itself | Reports stay on the Mac. "Report" opens a GitHub issue form filled with the redacted report, which you read and send yourself. | `CrashReports.swift`, `CrashReporter.swift` |
| Chrome Web Store | `clients2.google.com`, `googleusercontent.com` | arrives with #42, when you install an extension | extension id, Chrome-like version | #42 |
| Remote agents | Cloudflare quick tunnel | only while you turn it on in Settings › Agents, and you run `cloudflared` yourself | MCP requests and answers, including page text agents read | `RemoteMCP.swift`, `RemoteAgentServer.swift` |

Not found anywhere in the code: analytics, telemetry, A/B testing, install pings, search
suggestions, a sync server, ads, an account. The privacy check fails on known analytics and
crash SDKs.

macOS itself may contact Apple for certificate checks (OCSP), Gatekeeper and MetricKit; that is
the system, the same for every app.

## 3. Web tracking

| Protection | Koru | How | Safari | Brave |
|---|---|---|---|---|
| Third-party cookies | Blocked | WebKit tracking prevention, on in third-party apps unless Info.plist has `NSCrossWebsiteTrackingUsageDescription` (now checked in CI). Mode is "all third-party cookies", with the Storage Access API. **not verified on a Mac** | Blocked | Blocked |
| Storage partitioning | Yes | Same: third-party localStorage, IndexedDB, service workers and HTTP cache are keyed by the top site | Yes | Yes |
| Trackers and ads | Blocked | EasyList and EasyPrivacy compiled to WebKit content rules, on by default, per-site off switch | No list blocker | Yes |
| Cookie banners | Rejected | `CookieBanners` feature clicks "reject" (local rules) | No | Yes |
| Link tracking parameters | Removed (after PR "Tracking protection") | `LinkTracking.stripped(_:)` in BrowserCore, on links and typed addresses | In private browsing and with advanced protection | Yes |
| Referrer | Cut to the origin across sites | WebKit default `strict-origin-when-cross-origin`, and tracking prevention trims cross-site referrers | Same | Same |
| Global Privacy Control | Sent on macOS 27+ (after PR "Tracking protection") | `WKWebpagePreferences.globalPrivacyControlEnabled` | Yes | Yes |
| Fingerprinting | WebKit defaults; advanced protection as a setting, off by default | Koru presents itself as this Mac's Safari, so it blends with Safari users. `settings.fingerprintingProtection` sets WebKit's advanced protection (`_networkConnectionIntegrityPolicy`, bits `Enabled` and `EnhancedTelemetry`) on each page load (PA-05) | Advanced protection | Randomization |
| Bounce tracking | WebKit's tracking prevention | Classifies and deletes bounce trackers' data | Same | Debouncing |
| HTTPS | HTTPS first, HTTP only after asking | `HTTPSUpgrade` in BrowserCore, on by default (`settings.httpsUpgrade`) | HTTPS first | HTTPS by default |
| WebRTC local IP | Hidden until camera or microphone are allowed | WebKit ICE candidate filtering; connections relay-only (WebRTC IP protection) | Same | Option to restrict |
| DNS | System resolver | No API in WebKit | System | DoH option |

## 4. What stays on disk, and where

All of it inside the sandbox container `~/Library/Containers/<bundle id>/Data/Library/`.

| Data | File | Per profile | Cleared by |
|---|---|---|---|
| Cookies, local storage, cache | `WebKit/WebsiteDataStore/<profile id>/` | Yes (`WKWebsiteDataStore(forIdentifier:)`) | Deleting the profile; `privacy.clearWebsiteData`, Settings › Websites |
| A container's cookies, local storage, cache | `WebKit/WebsiteDataStore/<container id>/` | Yes, one store per container | `containers.remove`; deleting the profile; `privacy.clearWebsiteData` |
| Containers (names, colors) | `Containers.json` | Yes | `containers.remove` |
| History (up to 5,000 pages) | `Application Support/<bundle id>/Profiles/<id>/History.json` | Yes | `history.clear` |
| Open tabs and their back/forward lists | `Session.json`, `TabHistory/<tab id>.bin` | Yes | Closing tabs |
| Favorites, pinned tabs, folders | `Library.json` | Yes | |
| Site permissions | `Permissions.json` | Yes | `permissions.reset` |
| Site icons | `Caches/Favicons/` | No (shared); private windows keep theirs in memory | `history.clear` |
| Downloads list | `Downloads.json` | No | Downloads panel |
| Crash reports | `CrashReports.json` | No | Settings |
| Agent tokens, shared sign-in sites | `Agents.json`, `SharedSignIns.json` (sites only, never cookies) | No | Settings › Agents |
| Settings, shortcuts, site rules | `Settings.json`, `Shortcuts.json`, `SiteProfileRules.json` | No | |

Shared sign-ins copy the cookies of sites you pick from one of your profiles into the agent
profile. Nothing is shared until you add a site.

Private window (arrives with #36): its own `WKWebsiteDataStore.nonPersistent()`, no history, no
saved tabs, permissions in memory, agents can't see it. Gap found here: site icons from private
tabs went through the shared, disk-backed icon store (PA-01). PR "Tracking protection" keeps
private-window icons in memory.

## 5. Proposals

New features this audit suggests. None is in the backlog until the owner says yes.

| ID | Proposal | For | Cost |
|---|---|---|---|
| P-1 | Fingerprinting protection (canvas and audio noise, WebKit's advanced protection), as a setting | PA-05 | Done: a setting, off by default |
| P-2 | More private search engines: Brave Search, Kagi, Startpage, Ecosia | PA-11 | Done |
| P-3 | Turn off WebRTC per site, so a VPN can't leak your address | PA-12 | Done: WebRTC IP protection |
| P-4 | A proxy per profile (SOCKS or HTTP), for example work traffic through the office | PA-13 | Medium, macOS 14+ API |

P-4 is not a privacy tool with today's public API (checked 2026-12-16, security finding ZZ-3).
`WKWebsiteDataStore.proxyConfigurations` covers TCP only: QUIC (HTTP/3 and WebTransport) goes
straight to the site, and no proxy is ever offered to it (Apple DevForums thread 850031, FB24760235;
mysk.blog 2026-08-04). An HTTP/3 connection or alt-svc entry learned before a network or VPN change
can also outlive it, and a changed proxy doesn't move live connections. The fixes are all out of
reach: the alt-svc cache is only removable as `_WKWebsiteDataTypeAlternativeServices` (SPI; the
public `WKWebsiteDataType…` constants have no such type), HTTP/3 can only be turned off through
private WebKit preferences (`assumesHTTP3Capable` exists for `URLSession` requests, not for
WKWebView), and Koru uses no SPI. So if P-4 is built, it must say plainly that it routes web pages
but not HTTP/3 or WebTransport, refuse to be described as hiding your address, and swap to a new
data store when the proxy changes. A system VPN, which tunnels everything, is the private option.
Built as `profiles.setProxy` (docs/features/profile-proxy.md): it says all of the above, and
instead of swapping stores, which would lose session data, it says a change reaches open
connections after a restart.

## 6. Things to verify on a Mac

1. Tracking prevention is on (PA-10): now in the smoke test, `-SmokeTest YES -SmokeOnly trackingPrevention`.
2. A cross-site cookie test page (for example `https://www.cookiestatus.com`) shows third-party cookies blocked.
3. A link with `?utm_source=x&fbclid=y` lands without them.
4. On macOS 27, `navigator.globalPrivacyControl` is `true` and a header echo shows `Sec-GPC: 1`.
5. `https://browserleaks.com/webrtc` shows no local and no public address, also after camera access.
6. Little Snitch or `nettop` over a day of idle use shows only the hosts in section 2.

## 7. How this audit is kept current

Any PR that adds a host, a file on disk, or changes a protection updates sections 2 to 4 and the
claims in [PRIVACY.md](../PRIVACY.md). The privacy check already fails on a new host or
entitlement. Redo the whole audit before each stable release, with the architecture review.
