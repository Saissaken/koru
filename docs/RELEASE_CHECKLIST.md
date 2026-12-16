# Release checklist for 1.0

What Koru needs before a public 1.0. Details and APIs for each line: [FEATURE_GAPS.md](FEATURE_GAPS.md).
Check a line in the PR that finishes it.

## Browsing basics

- [x] Find in page: ⌘F, ⌘G, ⌘⇧G (`page.findText`)
- [ ] Downloads with a panel (PR #24)
- [x] History in ⌘T (`history.search`, `history.clear`)
- [ ] History view and clearing by time range
- [x] Print and save as PDF (⌘P)
- [ ] Error pages for offline, DNS and server errors, with Try Again
- [ ] Web content crash: banner and a reload loop guard
- [ ] Back and forward history survives a restart

## Privacy and trust

- [x] Site permissions: camera, microphone, location (macOS 27), notifications
- [ ] Screen sharing, pop-ups and autoplay per site
- [ ] Certificate errors: clear page, "visit anyway" for the session only
- [ ] HTTPS upgrade with fallback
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

## Distribution

- [ ] Developer ID signing and notarization (needs a paid Apple Developer account)
- [ ] Apple Passwords and passkeys (needs Developer ID and Apple's browser entitlement)
- [x] Auto-update with Stable and Nightly channels
