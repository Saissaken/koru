## Web notifications

- Pages get the standard `Notification` API. An allowed site's notifications show in macOS, with the
  site as subtitle, grouped by site; one with the same tag replaces the last. Clicking one brings its
  tab forward and runs the page's `onclick`.
- They work while the site's tab is open, even in the background. Push messages with the tab closed
  need service worker push, which WebKit doesn't offer to other apps. See [FEATURE_GAPS.md](../FEATURE_GAPS.md).
- The first site you allow makes macOS ask once whether Koru may show notifications.
- Only secure pages (HTTPS, or HTTP on this Mac) can ask or notify, checked in Koru itself, so an HTTP
  page that someone on the network rewrote can't. Titles and bodies lose invisible and direction
  characters, and a site can only replace or withdraw its own notifications.
