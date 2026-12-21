# Feature gaps

What Koru lacks next to Safari 27, Chrome, Arc and other WebKit browsers for Mac (Orion, Ora),
and what WebKit lets a third-party app do. Written December 2026, against main and the open PRs.

Koru runs on the system `WKWebView`, targets macOS 15.4, builds with the macOS 26/27 SDK and is
signed ad-hoc (no Apple Developer account yet). What exists today: [FEATURES.md](FEATURES.md).
What's planned: [BACKLOG.md](BACKLOG.md). Every item below also needs commands
([COMMANDS.md](COMMANDS.md)).

**Koru today:** Has · Partial · In progress (PR #N) · Missing.
"API" means a public WebKit or macOS API unless the row says otherwise.

## Must have for 1.0

People expect these from any browser. They have public APIs and no Apple account is needed.

| Feature | Koru today | WebKit API or approach | Notes |
|---|---|---|---|
| Find in page (⌘F, ⌘G) | Has | `NSTextFinder` with the `WKWebView` as client (macOS 10.15.4); `find(_:configuration:)` with `WKFindConfiguration` for `page.findText` | `isFindInteractionEnabled` is iOS only. Edit › Find, `page.findText`, `page.findNext`, `page.findPrevious`. |
| Downloads | Has | `WKDownloadDelegate`, `.download` policy in `decidePolicyFor` | Downloads folder, small panel, `downloads.*` commands. |
| History | Partial | Own store in BrowserCore | ⌘T search, `history.search`, `history.clear` (all, or the last hour, today, today and yesterday). Still needed: a History view. |
| Camera and microphone prompts | Has | `webView(_:requestMediaCapturePermissionFor:initiatedByFrame:type:decisionHandler:)` (macOS 12) | Own prompt, remembered per site and profile; Settings › Websites; `permissions.*`. Screen sharing (`getDisplayMedia`) shows the macOS picker through the private display-capture delegate (see audits/COMPAT_AUDIT.md). WebRTC checkers built for Chrome (testrtc, webcasts.com/webrtc) report a wrong camera size in every WebKit browser: they read the video size after stopping the camera, and WebKit then reports 0x0. Calls are not affected; the smoke test checks the size while the camera plays. |
| Print and save as PDF (⌘P) | Has | `printOperation(with:)`, `createPDF(configuration:)` | `page.print` (you only), `page.savePDF` (agents: Downloads only). Save as PDF makes one long page; the print panel makes paged PDFs. |
| Web Inspector / Inspect Element | Has | `isInspectable`, the `developerExtrasEnabled` preference, WebKit's inspector object | Right-click › Inspect Element, ⌥⌘I, `page.inspect`. The preference and the inspector object are not public API, so both are guarded. |
| View source | Has | Web Inspector › Sources | Through Inspect Element, as in Safari. |
| Default browser | Has | `NSWorkspace.setDefaultApplication(at:toOpenURLsWithScheme:)` | Settings › General and `app.makeDefaultBrowser`; macOS asks to confirm. |
| Private window | Has | `WKWebsiteDataStore.nonPersistent()` | ⌘⇧N turns the window private: no history, no saved tabs or permissions, notifications refused, invisible to agents. Tinted sidebar and a Private badge. `private.open`, `private.close`. |
| Certificate errors | Has | `didReceive challenge`, `didFailProvisionalNavigation` with `NSURLErrorServerCertificate*` | Error page with Show Certificate and Visit Anyway (`site.visitAnyway`) for that certificate until quit; never for HSTS sites. |
| Error pages (offline, DNS) | Has | `didFailProvisionalNavigation` + a native error page | Try Again; offline pages retry when back online. |
| HTTPS upgrade | Has | Rewrite `http://` in `decidePolicyFor`, fall back on failure | On by default, `settings.httpsUpgrade`. HTTP fallback lasts until quit. |
| Fraudulent site warning | Has | `isFraudulentWebsiteWarningEnabled` | Uses Apple's Safe Browsing proxy, same as Safari. |
| Web page crash recovery | Has | `webViewWebContentProcessDidTerminate` | Reloads; stops after 3 crashes in 10 minutes and says so. |
| Fullscreen video | Has | `isElementFullscreenEnabled` | Check the window without title bar (PR #26) still enters fullscreen cleanly. |
| Picture in Picture | Has | WebKit's PiP button, plus `media.pictureInPicture` (⌃⌘P) via `requestPictureInPicture` | Works without native controls and in embedded frames. Never automatic. |
| Session restore | Has | Own store | Tabs and split are saved per profile. Back/forward lists are not: add `interactionState` (macOS 12). |
| Context menu basics | Partial | Default WKWebView menu; `willOpenMenu(_:with:)` on a subclass to edit it | Open in new tab, copy link work. Add "Open in Profile…", "Share". |
| Keyboard shortcut parity | Partial | Main menu | Missing vs Safari: ⌘F, ⌘G, ⌘P, ⌘Y (history), ⌘⌥I (inspector), ⌘. (stop). |
| Accessibility / VoiceOver | Partial | WKWebView is accessible; sidebar and command bar need labels, focus order, rotor | Needs an audit with VoiceOver and Full Keyboard Access. |
| Spell check menu | Partial | WebKit checks as you type; add Edit › Spelling and Grammar items (`NSTextChecking` selectors) | Corrections and "Learn Spelling" need the menu items. |

## Should have

Common in Safari, Chrome or Arc. Doable today, but not needed for a first release.

| Feature | Koru today | WebKit API or approach | Notes |
|---|---|---|---|
| Tab search | Partial | Command bar | ⌘T already finds open tabs. A tab list command for agents exists (`tabs.list`). |
| Per-site zoom | Done | `pageZoom` saved per site | `site.zoom`; Zoom In/Out change every tab of the site and are remembered per profile. |
| Per-site settings | Partial | Own store; apply at navigation | Permissions, pop-ups, autoplay and zoom are per site. |
| Reader mode | Missing | Bundle Mozilla Readability (Apache 2.0) in its own content world | In backlog "Later". |
| Share menu | Missing | `NSSharingServicePicker` | Share current page by Mail, Messages, AirDrop. |
| Handoff | Done | `NSUserActivity` with `webpageURL` | Lets an iPhone or iPad pick up the same page. |
| Translate page | Missing | Translation framework (`TranslationSession`, macOS 15); walk text nodes from a content-world script | Safari does it natively. On-device, private. |
| Autoplay policy | Has | Private per-load `_autoplayPolicy` on `WKWebpagePreferences` | Sound waits for a click by default; Allow or Block per site (`permissions.set autoplay`). |
| Clipboard permission | Partial | WebKit asks with its own paste callout | Nothing to build now; check it works in sandbox. |
| Bookmarks and import | Missing | Parse Safari `Bookmarks.plist` (needs user-selected file access) and Chrome `Bookmarks` JSON | Favorites cover top sites only. Import should also bring history. |
| Web notifications (tab open) | Has | Polyfill `window.Notification`, message bridge to `UNUserNotificationCenter` | Works while the tab is open (even in the background). Click brings the tab forward. |
| Geolocation | Partial | `webView(_:requestGeolocationPermissionFor:initiatedByFrame:decisionHandler:)`, public from macOS 27 | Own prompt on macOS 27+. Earlier systems keep WebKit's default behavior. |
| Content blockers | Has | `WKContentRuleList` (AdBlock feature) | Add a per-page blocked count (backlog). |
| Cookie banners | In progress (PR #23) | DuckDuckGo Autoconsent (MPL 2.0) | Safari 27.3 adds its own setting. |
| Sites that open in a profile | In progress (PR #22) | Own rules | |
| Global Privacy Control | Missing | Send `Sec-GPC: 1` and set `navigator.globalPrivacyControl` with a user script | Safari 27 sends it. Check for a public WKWebView switch in the 27 SDK first. |
| Crash reporting | Missing | MetricKit (`MXCrashDiagnostic`) or a local log the user can send | No telemetry: report only when the user chooses. |
| Tab groups / spaces | Missing | Own model in BrowserCore | Arc Spaces, Safari Tab Groups. `Space` is already planned in ARCHITECTURE.md. |
| Pinned / vertical tab polish | Partial | Own UI | Favorites act as pinned tabs. |
| Audio indicator and mute | Done | `requestMediaPlaybackState`, `_setPageMuted:` (Safari's) | Speaker in the tab row; click or `tabs.mute` mutes. |

## Later

| Feature | Koru today | WebKit API or approach | Notes |
|---|---|---|---|
| Web extensions | Built | `WKWebExtensionController`, `WKWebExtensionContext` (macOS 15.4) | Chrome-style MV3 extensions. Installed from the Web Store or files, popups from ⌘T. Updates and native messaging in backlog. |
| Address and card autofill | Missing | Own store in Keychain; fill with a content-world script | WebKit's own AutoFill is Safari-only. Store cards only with Keychain and Touch ID. |
| Own password manager | Missing | Keychain items + fill script; macOS 27 `willSubmitForm` helps capture | Second best to Apple Passwords (see Blocked). Big trust risk; maybe skip. |
| Back/forward per-tab menu | Missing | `backForwardList` | Long-press on Back in Safari. |
| Screenshot of page for users | Missing | `takeSnapshot(with:)` | `page.screenshot` exists for agents. Backlog. |

## Blocked (needs Apple account or no public API)

| Feature | Koru today | WebKit API or approach | Notes |
|---|---|---|---|
| Developer ID signing and notarization | Missing | Paid Apple Developer Program | Without it Gatekeeper warns on first open, and `disable-library-validation` must stay. Unlocks most rows below. |
| Apple Passwords and passkeys | Missing | `com.apple.developer.web-browser.public-key-credential` and AutoFill browser entitlement, granted by Apple | Needs Developer ID and Apple's approval. |
| Web Push (tab closed) | Missing | No public WKWebView API for service-worker push | Only Safari and web apps added to the Dock get it. |
| FairPlay DRM (Netflix, Apple TV+, Spotify) | Partial | EME/FairPlay runs in WKWebView; no app API | Many services work with a Safari user agent (Koru sends one). Netflix fails often in other WebKit browsers; no public fix. Widevine is not possible. |
| Safari's own features (iCloud Tabs, Tab Groups sync, iCloud Private Relay, Apple Pay on all sites) | Missing | Private or Safari-only | Apple Pay in WKWebView works only under limits (no injected scripts on the page). Check before promising it. |

## Notes on the order

1. Find in page, downloads, history, print and error pages are the gaps a new user hits on day
   one. Two are already in PRs.
2. Certificate errors (permission prompts and the private window are done) are trust items: cheap to build
   and expected by people who care about privacy, which is Koru's audience.
3. Notifications and geolocation (macOS 27) are done; they unblock web apps such as Gmail,
   Slack and maps.
4. A Developer ID is the single step that unblocks the most: notarization, passkeys, Apple
   Passwords, and removing `disable-library-validation`.

## Sources

- https://webkit.org/blog/17967/news-from-wwdc26-webkit-in-safari-27-beta/
- https://developer.apple.com/documentation/webkit/wkuidelegate/webview(_:requestgeolocationpermissionfor:initiatedbyframe:decisionhandler:)
- https://developer.apple.com/videos/play/wwdc2026/204/
- https://forums.macrumors.com/threads/safari-27-adds-support-for-global-privacy-control.2486680/
- https://9to5mac.com/2026/11/11/ios-27-3-adds-new-setting-to-bypass-website-cookie-popups-eventually/
- https://developer.apple.com/documentation/webkit/wkwebextensioncontroller
- https://developer.apple.com/documentation/translation/translationsession
- https://developer.apple.com/wwdc24/10117
- https://orionfeedback.org/d/12048-orion-doesnt-work-with-some-video-playback-netflix
- https://github.com/the-ora/browser
