## Privacy and security

- How the app is protected, and what's missing: [SECURITY.md](../SECURITY.md).

- App Sandbox and hardened runtime. No telemetry, no account, no server of our own.
- Pages can't open windows without a click; non-web content isn't displayed.
- The helpers Koru adds to pages (console capture for agents, web notifications) use names that
  change every launch, so a site can't look for them to tell that you use Koru.
- What Koru promises, and how to check it: [PRIVACY.md](../PRIVACY.md); the full review:
  [audits/PRIVACY_AUDIT.md](../audits/PRIVACY_AUDIT.md).
- Tracking parameters come off links: [Clean links](clean-links.md).
- Global Privacy Control (`Sec-GPC: 1`, `navigator.globalPrivacyControl`) on macOS 27 and later.
- Site icons load with Safari's user agent, without cookies and without a shared cache. Icons
  from a private window stay in memory. History › Clear forgets them too.
- ⌘T **Clear Cookies and Website Data** (`privacy.clearWebsiteData`, optional `site`) signs you
  out and forgets what sites stored in the active profile; open pages of those sites reload.
  Also in Settings › Websites › Website Data, with Clear History. Other profiles keep theirs.
