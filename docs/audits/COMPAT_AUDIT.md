# Web compatibility audit

What breaks in Koru that works in Safari or Chrome, December 2026. Read as a competitor would:
where would a reviewer find Koru failing a site people use every day?

Koru runs on the system `WKWebView`. The engine is the same WebKit as Safari 27.3 (also shipped
for macOS 26 and 15), so **rendering and JavaScript match Safari**. What differs is everything
Safari's own app adds around the engine: delegate callbacks Koru must answer, Apple
entitlements, and Safari-only services. Gaps against Chrome are WebKit's, and Koru can't fix those.

Related: [WEB-COMPATIBILITY.md](../WEB-COMPATIBILITY.md) (user agent, error pages),
[FEATURE_GAPS.md](../FEATURE_GAPS.md) (browser features), [RELEASE_CHECKLIST.md](../RELEASE_CHECKLIST.md).

**Severity:**
- P0: a top site or a common flow fails.
- P1: a feature people notice is missing or degraded.
- P2: rare, or has a workaround.

**Fix:**
- **Koru**: Koru's code can fix it.
- **Apple**: needs a paid Developer ID or an entitlement from Apple.
- **WebKit**: the engine doesn't have it; nothing to do but explain.

## Fixed by this audit

| # | Finding | Sev | What changed |
|---|---|---|---|
| C1 | When a sign-in popup closed itself (`window.close()`, the last step of "Sign in with Google/Apple/Microsoft/GitHub" popups), Koru **closed the whole browser window**. | P0 | Only the popup's tab closes, and Koru goes back to the page that opened it. Smoke-tested. |
| C2 | Screen sharing in Meet, Zoom, Teams, Discord and Slack failed at once with `NotAllowedError`. Because Koru answers WebKit's camera/microphone delegate, WebKit refuses `getDisplayMedia` unless the app also answers the display-capture delegate (WebKit bug 271688). | P0 | Koru answers it by selector, like the location prompt. macOS's own screen/window picker appears. Tabs nobody sees (agents) are refused. |
| C3 | Sites that ask for a password before the page (HTTP Basic, Digest or NTLM: routers, NAS, printers, staging servers, intranets) only showed "401". WebKit shows no prompt by itself. | P1 | A sheet asks for the user name and password, and warns when the connection isn't secure. The answer is kept for the session. Background tabs never ask. |
| C4 | "Present as Chrome everywhere" also applied on Google, Microsoft and Apple sign-in pages and Cloudflare checks. A Chrome UA on WebKit without Chrome's client hints is what Google flags as "This browser may not be secure", and what makes Cloudflare loop. | P1 | Sign-in and challenge hosts stay Safari unless a rule names that exact host. Tested on Linux. |
| C6 | The page's own Print button (`window.print()`) did nothing. | P1 | It opens the print panel, like ⌘P. Background tabs and a second panel are refused. |
| C5 | No test caught a feature being switched off by an engine setting. | P1 | New CI suite, described below. |

## Compat suite in CI

The macOS smoke test (`-SmokeTest YES`, `SmokeTest+WebPlatform.swift`) now runs on every Mac change and weekly:

- **Web platform probe** (`BrowserCore/WebPlatformProbe.swift`, tested on Linux):
  - About 40 features run on a real HTTPS page: service workers, IndexedDB, OPFS, Wasm,
    WebRTC, getUserMedia, getDisplayMedia, MSE, EME, WebCodecs, WebGL2, WebGPU, WebAuthn,
    async clipboard, notifications, fullscreen, popover, view transitions, anchor positioning
    and more.
  - Each feature records the first Safari version that has it. CI **fails** if a required
    feature is missing for the running Safari.
  - Features that depend on hardware or Apple entitlements (WebGPU, PushManager, Payment
    Request, PiP, WebTransport) are only reported.
- **Sign-in popup**: `window.open` returns a popup tab with `window.opener`, and
  `window.close()` closes only that tab, goes back to the opener, and leaves the window open.
- Already covered before this audit:
  - the Safari UA and Chrome per site;
  - FairPlay availability;
  - error pages;
  - Back after a nap;
  - the camera through a mock device (`checkWebCompatibility`, `checkPermissions`).

Not automated, and why:
- Real top sites need accounts, and they rate-limit or captcha CI IPs.
- The CI Mac is a virtual machine with no real GPU or DRM hardware, and the container's proxy
  blocks Meet, Zoom and Teams.
- These stay on the manual list at the end.

## Platform features

"Koru" is what Koru does today, after this audit.

| Area | Safari 27 | Chrome | Koru | Sev | Fix | Notes |
|---|---|---|---|---|---|---|
| Sign-in popups (OAuth) | Yes | Yes | Yes | — | — | Fixed (C1). Popups open as a tab; Chrome opens a small window. |
| Popup blocked notice | Yes | Yes | Yes | — | — | Fixed. A page-world wrapper on `window.open` reports calls that got no window; an icon by the address offers Open and "Always Allow Pop-ups" (`permissions.openBlockedPopUp`). |
| HTTP Basic/Digest/NTLM sign-in | Yes | Yes | Yes | — | — | Fixed (C3). Saving these passwords to the Keychain is not done. |
| Client certificates (smart cards, some banks, government, corporate SSO) | Yes | Yes | Yes | — | — | Fixed. A sheet lists the Keychain's identities the site accepts, smart cards included (`com.apple.security.smartcard`), and sends the chain's intermediates. The choice is kept per website data store until quit; hidden tabs never send one. Untested against a real client-cert site. |
| Passkeys and security keys (WebAuthn) | Yes | Yes | **No** | P0 | Apple | Fails with `AuthorizationError 1004` without `com.apple.developer.web-browser.public-key-credential`. Only a paid team's Account Holder can request it. Until then Koru tells pages it has no platform authenticator or passkey autofill, so sites offer the password first, and a request that fails anyway shows a notice (`PageController+Passkeys.swift`). |
| Apple Pay | Yes | Partial | **No** | P2 | WebKit | Not available in macOS `WKWebView` at all. |
| Web Push (tab closed) | Yes | Yes | **No** | P1 | WebKit | No WKWebView API, not even Declarative Web Push. With the tab open, notifications work through Koru's bridge. |
| Service workers | Yes | Yes | Yes | — | — | In the probe. |
| Offline Google Docs/Gmail | No | Yes | No | P2 | WebKit | Google offers offline mode only in Chrome and Edge. |
| PWA install ("Add to Dock") | Yes | Yes | **No** | P2 | — | No API to reuse Safari's. Orion builds its own launcher apps. Decided against for Koru (December 2026): sites stay tabs and favorites. |
| Downloads | Yes | Yes | Yes | — | — | `download` links, attachments, unknown types. Blob and data URLs go through `shouldPerformDownload`. |
| File uploads | Yes | Yes | Yes | — | — | `runOpenPanelWith` handles multiple files and folders, and passes the `accept` types to the panel through WebKit's `_acceptedMIMETypes` and `_acceptedFileExtensions`, like Safari. |
| Drag and drop of files | Yes | Yes | Yes | — | — | WKWebView handles drops on inputs and drop zones. |
| PDF viewer | Yes | Yes | Yes | P2 | Koru | WebKit shows PDFs inline with its own controls. ⌘P prints it and Save as PDF saves it. |
| ⌘P print and Save as PDF | Yes | Yes | Yes | — | — | `page.print`, `page.savePDF`. |
| `window.print()` (tickets, invoices, boarding passes) | Yes | Yes | Yes | — | — | Fixed (C6). WebKit calls the private `_webView:printFrame:pdfFirstPageSize:completionHandler:`, so the page's own Print button opens the same panel as ⌘P. |
| Fullscreen API | Yes | Yes | Yes | — | — | `isElementFullscreenEnabled`, in the probe. |
| Picture in Picture | Yes | Yes | Partial | P2 | Koru | WebKit's button in native controls. Sites with custom players (YouTube) need the standard API: the probe reports it, so the CI log tells us if it's on. No "pop out video" command yet. |
| Clipboard (async API) | Yes | Yes | Yes | — | — | `read()` shows WebKit's Paste callout, like Safari. |
| Camera and microphone | Yes | Yes | Yes | — | — | Own prompt, per site. |
| Screen sharing | Yes | Yes | Yes | — | — | Fixed (C2). Not remembered per site, like Safari. Per-site Block is on the backlog. Tab and system audio sharing are Chrome-only (Zoom, Meet). |
| WebRTC | Yes | Yes | Yes | — | — | Meet, Zoom, Teams, Discord work like Safari. Slack huddles are Chrome/Firefox only, for Safari too. |
| DRM (FairPlay) | Yes | Widevine | Yes | P1 | — | Netflix, Spotify and Apple TV want the Safari UA (Koru's default). Apple Music web refuses non-Safari WebKit apps. Widevine-only services don't work in any WebKit browser. |
| WebGPU | macOS 26+ | Yes | macOS 26+ | P2 | WebKit | `navigator.gpu` is missing on macOS 15 even with Safari 26. In the probe, report only. |
| WebCodecs | Yes | Yes | Yes | — | — | Video since 16.4, audio since 26, ImageDecoder in 27.3. |
| WebTransport | 26.4 | Yes | 26.4 | — | — | Reported. |
| File System Access (`showOpenFilePicker`) | No | Yes | No | P2 | WebKit | WebKit opposes it; sites fall back to uploads. OPFS works. |
| WebUSB, Bluetooth, Serial, HID | No | Yes | No | P2 | WebKit | Firmware flashers, Arduino web IDEs and some hardware wallets need Chrome. Say so in the error-page help. |
| Link Tracking Protection, Advanced Fingerprinting Protection | Yes | No | Partial | P1 | Koru | No public WKWebView switch. Koru strips tracking parameters itself ("Clean links"); fingerprinting protection is a setting, off by default, set through private API (`settings.fingerprintingProtection`). |
| Global Privacy Control | Yes | No | Check | P2 | Koru | `WKWebpagePreferences` has a public switch in the 27 SDK. Turn it on where the SDK has it. |
| HTTPS-first | Yes | Yes | Yes | — | — | `preferredHTTPSNavigationPolicy` is public now. |
| Lockdown Mode per site | Yes | — | No | P2 | Koru | `isLockdownModeEnabled` is public in `WKWebpagePreferences`. |
| Web Inspector | Yes | Yes | Yes | — | — | `isInspectable` is on; `page.inspect` opens it. |

## User agent strategy

- **Default: exactly this Mac's Safari.**
  - Matches the engine, client hints (none), TLS and feature set.
  - Bot checks (Cloudflare, hCaptcha, Akamai) and sign-in risk engines (Google, Microsoft)
    see a consistent browser.
  - DRM players offer FairPlay.
- **Per-site Chrome/Firefox/Edge** is for sites that sniff names, like old bank portals,
  "use Chrome" walls and some government sites. The engine stays WebKit, so a site that tests
  features behaves the same.
- **Sign-in and challenge hosts never inherit a spoof** (C4):
  - `accounts.google.com`, `accounts.youtube.com`, `login.microsoftonline.com`,
    `login.live.com`, `login.microsoft.com`, `appleid.apple.com`, `idmsa.apple.com`,
    `challenges.cloudflare.com`;
  - a rule naming the exact host still wins.
- **Known limit:** the user agent belongs to the whole web view, so an iframe (a Cloudflare
  Turnstile widget inside a spoofed site) sees the page's UA.
- **Google "This browser or app may not be secure":** Google blocks OAuth in embedded web
  views (`disallowed_useragent`), and the block is fuzzy:
  - Orion users still see it when they start from docs.google.com, not from google.com.
  - Keep the Safari UA and no user scripts on accounts.google.com.
  - If reports come in, the escape hatch is to sign in through `ASWebAuthenticationSession`
    and copy the cookies into the profile. That is not built; it waits for evidence.

## Top sites

What a person should expect, by category. "Safari parity" means Koru does what Safari does,
including Safari's own limits. Sites from the top-100 lists (Similarweb and Cloudflare Radar,
2026) are grouped where they behave the same.

| Category | Sites | Status in Koru | Remaining risk |
|---|---|---|---|
| Google | Search, Gmail, Drive, Docs, Sheets, Slides, Calendar, Maps, YouTube, Meet | Safari parity. Meet screen share fixed (C2). Sign-in popups fixed (C1). | Offline mode and Gmail desktop notifications are Chrome-only for Google. Sign-in may show "not secure" now and then (see above). Meet noise cancellation is Chrome-only. |
| Microsoft 365 | Outlook, Teams, Word, Excel, PowerPoint, OneDrive, Bing, LinkedIn | Safari parity. Teams screen share fixed. | Teams has no background effects or pop-out in any browser. Company SSO with client certificates works through the Keychain picker; untested against a real site. |
| Design and docs | Figma, Canva, Notion, Miro, Photopea, Airtable, Linear | Safari parity. WebGL2 and Wasm in the probe. | Figma's WebGPU renderer only on macOS 26+. Local fonts in Figma need its font helper, as in Safari. |
| Chat and calls | Slack, Discord, WhatsApp Web, Telegram, Messenger, Zoom web | Safari parity. Screen share fixed. | Slack huddles are Chrome/Firefox only. Zoom web has no virtual background or tab audio in Safari. Push with the tab closed isn't possible (keep these as tabs or favorites). |
| Streaming | Netflix, YouTube, Twitch, Spotify, Disney+, Max, Prime Video, Apple TV | FairPlay through EME with the Safari UA. | Apple Music web refuses third-party WebKit. 4K/HDR tiers are unverified. Netflix has failed in other WebKit browsers before. Check by hand on each macOS major. |
| Shopping and payments | Amazon, Mercado Libre, eBay, PayPal, Stripe Checkout, Shopify | Safari parity, except Apple Pay. | Apple Pay buttons don't show (not in WKWebView). Payment popups (PayPal, 3-D Secure) rely on C1. |
| Banks | Big banks, brokers and fintech apps | Safari UA passes allow-lists. | Banks that require a passkey or security key fail until the entitlement. Client-cert banks are untested. |
| Developer | GitHub, GitLab, Stack Overflow, Vercel, AWS, Google Cloud console, CodeSandbox, StackBlitz | Safari parity. GitHub's rate-limit was a Koru reload loop, fixed earlier. | WebContainers (StackBlitz) need SharedArrayBuffer with COOP/COEP, which WebKit has. Hardware-key 2FA on GitHub needs the entitlement. |
| AI | ChatGPT, Claude, Gemini, Perplexity, Copilot | Safari parity. Clipboard and file upload work. | Voice modes rely on getUserMedia (works). Screen-share features rely on C2. |
| Social and news | X, Reddit, Instagram, Facebook, TikTok, Wikipedia, news sites | Safari parity. | Cookie banners are handled by Koru's Autoconsent. |
| Government and old portals | Tax, ID and health portals | Per-site Chrome UA if they block Safari. HTTP auth works (C3). | Client certificates and smart cards use the Keychain picker; untested against a real site. |

## Still to do

Compatibility fixes, in priority order. They are also in [BACKLOG.md](../BACKLOG.md).

1. **"Pop-up blocked" notice** with Open, part of site permissions. (P1, M) Done.
2. **Passkeys**: blocked until there is a Developer ID and Apple grants the entitlement. Until
   then, sites offer the password first and Koru says why a passkey failed. (P0) Done, except the
   entitlement.
3. **Client certificates**: an identity picker from the Keychain. (P2, M) Done; check on a real
   client-cert site.
4. **Weekly top-site sweep** on the CI Mac, report only. It loads about 30 public pages without
   signing in and records errors, web process crashes and load time, so we learn when a site
   starts blocking WebKit. (P2, M) Done: `.github/workflows/site-sweep.yml` runs Saturdays (or by
   hand) the Debug app with `-SiteSweep <report.json>` (`SiteSweepRun.swift`; the list, the
   ok/slow/error/crash rules and the report are `SiteSweep` in BrowserCore, with tests). Each site
   gets 20 seconds in a new tab; the job summary shows the table and the JSON is an artifact. Only
   a broken build or sweep fails it. Debug-only code, so the release app never contacts these sites. Video call sites (Meet, Zoom, Teams, a WebRTC checker) also open WebKit's mock camera on their page and keep the start of the page's text, in a "Video calls" section.
5. **Pass `accept` filters to the open panel** where WebKit exposes them. (P2, S) Done.

Link-tracking parameters are already planned ("Clean links" in the backlog).

**Proposal, not in the backlog** (a new feature, so the person decides first): Global Privacy
Control and Lockdown Mode per site, through `WKWebpagePreferences`.

## Manual checks before each stable release

Real accounts, on a real Mac (not CI):
- Sign in with Google, Apple, Microsoft and GitHub, from a popup and with a redirect.
- Share a screen in Meet, Zoom web, Teams and Discord.
- Play Netflix, Spotify and Disney+.
- Upload a file and a folder in Drive.
- Drop a file in Slack.
- Print a boarding pass with `window.print()`.
- Open a PDF and save it.
- Log in to a router or NAS with HTTP auth.
- Sign in to a site that asks for a client certificate (a test CA, or a smart card if there is one).
- Run Figma with WebGPU on macOS 26.
- Take a YouTube video into Picture in Picture.
- Use the clipboard paste button in Google Docs.

## Sources

- Safari 27.3 release notes: https://developer.apple.com/documentation/safari-release-notes/safari-27_3-release-notes
- Google, embedded web views: https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/
- Google sign-in in Orion: https://orionfeedback.org/d/7103-google-sheets-blocks-login-this-browser-or-app-may-not-be-secure
- WebKit bug 240041 (Google blocks WebKitGTK): https://bugs.webkit.org/show_bug.cgi?id=240041
- WebAuthn in a WKWebView browser without the entitlement: https://developer.apple.com/forums/thread/774904
- Web Push in WKWebView: https://developer.apple.com/forums/thread/760767
- WebGPU needs macOS 26: https://bugs.webkit.org/show_bug.cgi?id=299237
- Screen sharing denied without the display-capture delegate: https://bugs.webkit.org/show_bug.cgi?id=271688
- Delegate selectors: https://github.com/WebKit/WebKit/blob/main/Source/WebKit/UIProcess/API/Cocoa/WKUIDelegatePrivate.h
- Printing blank or crashing on macOS 26: https://developer.apple.com/forums/thread/811901
- Apple Pay in macOS WKWebView: https://bugs.webkit.org/show_bug.cgi?id=282078
- Orion web apps: https://help.kagi.com/orion/features/web-apps.html
- Interop 2026: https://webkit.org/?p=17818
- Google Workspace browsers: https://knowledge.workspace.google.com/admin/support/troubleshooting/supported-browsers-for-google-workspace
- Teams web: https://learn.microsoft.com/en-us/microsoftteams/new-teams-web
- Zoom web: https://developers.zoom.us/docs/meeting-sdk/web/browser-support
- Slack: https://slack.com/help/articles/115002037526-Slack-system-requirements
- Cloudflare challenge loops: https://developers.cloudflare.com/cloudflare-challenges/troubleshooting/challenge-solve-issues/
