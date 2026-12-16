# Release checklist for 1.0

What Koru needs before a public 1.0. Details and APIs for each line: [FEATURE_GAPS.md](FEATURE_GAPS.md).
Check a line in the PR that finishes it.

## Browsing basics

- [x] Find in page: ⌘F, ⌘G, ⌘⇧G (`page.findText`)
- [x] Downloads with a panel
- [x] History in ⌘T (`history.search`, `history.clear`)
- [ ] History view and clearing by time range
- [x] Print and save as PDF (⌘P)
- [x] Error pages for offline, DNS and server errors, with Try Again
- [x] Web content crash: banner and a reload loop guard
- [ ] Back and forward history survives a restart

## Privacy and trust

- [x] Site permissions: camera, microphone, location (macOS 27), notifications
- [ ] Screen sharing, pop-ups and autoplay per site
- [ ] Certificate errors: clear page, "visit anyway" for the session only
- [x] HTTPS upgrade with fallback
- [x] Private window (`WKWebsiteDataStore.nonPersistent()`)
- [x] Fraudulent site warning
- [x] Ad and tracker blocking

## Mac integration

- [x] Make Default Browser command
- [x] Web notifications while the tab is open
- [ ] Share menu
- [ ] Handoff
- [ ] Keyboard shortcuts as in Safari (⌘F, ⌘P, ⌘Y, ⌥⌘I, ⌘⇧N, ⌘.)
- [ ] VoiceOver and Full Keyboard Access audit

## Developers

- [x] Inspect Element (View Source through the inspector)

## Reliability

- [x] Crash reports kept on the Mac (MetricKit diagnostics), shared only when you choose, with
  addresses and page content removed ([SECURITY.md](../SECURITY.md#crash-reports))
- [ ] Crash reports in Settings › Privacy (today: ⌘T and `diagnostics.*`)
- [ ] App Sandbox and Hardened Runtime review: every entitlement and exception justified, the
  temporary ones gone with Developer ID ([SECURITY.md](../SECURITY.md#sandbox-and-hardened-runtime))
- [x] Performance benchmarks with regression gates in CI ([PERFORMANCE.md](PERFORMANCE.md))
- [x] Security and privacy scans on every change and daily ([SECURITY_CHECKS.md](SECURITY_CHECKS.md))

## Distribution

- [ ] Developer ID signing and notarization (needs a paid Apple Developer account)
- [ ] Apple Passwords and passkeys (needs Developer ID and Apple's browser entitlement)
- [x] Auto-update with Stable and Nightly channels
