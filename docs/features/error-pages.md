## Error pages

- When a page can't load, Koru shows a native error page (offline, site not found, can't
  connect, timed out, invalid certificate, redirect loop, an empty error from the server)
  with Try Again. Offline pages retry by themselves when the Mac is back online.
- Addresses WebKit refuses outright (ports browsers never use, like `http://127.0.0.1:9/`) get the
  error page too. WebKit won't load even the error page there, so it loads at a stand-in address
  that never resolves and that no site can reach (`ErrorPageAddress`); the address bar, history and
  the Back menu still show the address that failed, and Back, Forward or a restored tab show the
  error page again without fetching anything.
- Each error also offers a way out, and each button runs a command, like the command bar:
  **Go Back** (`page.back`) when there is a page before, **Search for** the address that wasn't
  found (`tabs.open` with a search in your search engine), **Show Certificate**
  (`site.certificate`) on a certificate error when the site sent one, and **Clear Site Data**
  (`site.clearData`) on a redirect loop, which deletes the site's cookies and loads it again.
- **Visit Anyway** (`site.visitAnyway`) opens a site whose certificate is expired, not yet valid or
  not trusted (a router, a printer, a self-signed test server). It accepts that one certificate for
  that one host until Koru quits, in that profile only; a different certificate is refused again.
  The lock then shows an open padlock in red, "Opened despite an invalid certificate". Never
  offered when the handshake itself failed or the site wants a client certificate, and never for
  sites that must use HTTPS: every site on the HSTS preload list (Chromium's copy, refreshed
  weekly into `App/hsts-preload.txt` by `hsts-preload.yml`), plus, built into the code, the
  preloaded top-level domains (.app, .dev, .bank...) and best-known sites (google.com, github.com,
  paypal.com and others, with their subdomains), and any site that sent
  `Strict-Transport-Security` during this session. Agents can't use it.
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
