## Fingerprinting protection

- Off by default, because it can break some sites. Settings › Privacy › "Protect from
  fingerprinting", or ⌘T › Fingerprinting Protection (`settings.fingerprintingProtection`), turns
  it on for every page and every profile, private windows included. People only: agents can't
  change it.
- It is WebKit's Advanced Tracking and Fingerprinting Protection, the one Safari uses in private
  browsing: canvas and audio readings get a little noise per site, and other readings that tell
  Macs apart are made more alike. Koru keeps presenting itself as this Mac's Safari, so it still
  blends in with Safari users.
- What may break: drawing and photo sites that read pixels back from a canvas, some captchas and
  sign-in risk checks. Turn the setting off if a site misbehaves.
- WebKit offers it only as private API (`_networkConnectionIntegrityPolicy` on
  `WKWebpagePreferences`, bits `Enabled` and `EnhancedTelemetry`; see
  `FingerprintingProtection`). Koru sets it on each page as it starts loading, so a change counts
  from the next page you load. A macOS whose WebKit doesn't have it does nothing.
