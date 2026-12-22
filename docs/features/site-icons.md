## Site icons

- Each site's icon is fetched like a private page (no cookies, no shared cache) and cached on disk;
  icons seen only in a private window stay in memory, also when ⌃Tab's list or a ⌘T plan shows
  them first.
- A tab that hasn't loaded yet, like an imported one, asks its site for `/favicon.ico` and, without
  one, reads the site's front page (the same private way) for the icons it declares
  (`SiteIconLinks`). The globe stays only for sites with no icon.
- An icon that is only a dark shape gets a small light plate on the dark sidebar, and a white one a
  dark plate on the light sidebar (`IconTone`), so a black logo can be seen.
- Icons are decoded by `IconDecoder`, an XPC service inside the app with its own sandbox and no
  network or file access. The app gets back at most 64×64 pixels and never decodes the file
  itself: if the service fails or takes more than 5 seconds, the site keeps the globe.
- The disk cache keeps those pixels, not the site's file; icons cached by an older Koru are
  fetched again once. It's read off the main thread, and an icon arriving redraws only the rows
  showing that site.
- Icons load only from public addresses: a page can't point its icon at your router or a server on
  this Mac, unless the page is on that same server itself. Redirects are checked the same way.
