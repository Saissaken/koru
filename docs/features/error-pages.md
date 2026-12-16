## Error pages

- When a page can't load, Koru shows a native error page (offline, site not found, can't
  connect, timed out, invalid certificate, redirect loop, an empty error from the server)
  with Try Again. Offline pages retry by themselves when the Mac is back online.
- Each error also offers a way out, and each button runs a command, like the command bar:
  **Go Back** (`page.back`) when there is a page before, **Search for** the address that wasn't
  found (`tabs.open` with a search in your search engine), and **Show Certificate**
  (`site.certificate`) on a certificate error when the site sent one. There is never a way past a
  certificate error.
- The buttons talk to Koru only from Koru's own script world, added after its own error page
  loaded, so a website can't press them or fake them; only a real click counts, and Koru runs only
  what that error page offered.
- The error page looks like the rest of macOS: a small line drawing (Wi-Fi with a slash, a warning
  triangle or a torn page), a pill-shaped Try Again in the accent color and outlined secondary
  buttons, with a hover and a keyboard focus ring, full-strength text with Increase Contrast, and
  a short fade-in unless Reduce Motion is on. It loads nothing from the network.
- A page whose web process crashes reloads by itself; if it crashes 3 times in 10 minutes, Koru
  stops and says so. A tab in the background whose process ends goes to sleep instead and reloads
  when opened, so heavy sites aren't asked for the page again and again.
