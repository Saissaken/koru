## Web compatibility

- Koru presents as the Safari of this Mac (read from Safari, else from the macOS version), so
  sites don't call it outdated. Details in [WEB-COMPATIBILITY.md](../WEB-COMPATIBILITY.md).
- Settings › General › Browser identity, `userAgent.set` and `userAgent.setForSite` present as
  the latest Chrome, Firefox or Edge, everywhere or on one site (and its subdomains). The version is
  worked out from the release calendar, offline. The page reloads to pick it up.
- A page on screen whose web process ends reloads with a toast saying so. When a page can't load
  or keeps crashing, Koru shows its own error page: see
  [Error pages](error-pages.md). Links to other apps (mailto:, zoommtg:...) open those apps.
