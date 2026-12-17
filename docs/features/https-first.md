## HTTPS first

- An `http://` address Koru loads (typed, from ⌘T, a restored tab, an agent's `tabs.open`) is tried
  over HTTPS first, as Safari and Chrome do.
- If the site has no secure connection (nothing answers on HTTPS, nothing speaks TLS, or its HTTPS
  address redirects back to HTTP), Koru doesn't switch to HTTP by itself. It shows "This Site
  Doesn't Offer a Secure Connection", with Go Back and **Continue to HTTP Site**
  (`site.continueOverHTTP`). Continue loads it over HTTP, and that site stays on HTTP until Koru
  quits. Agents can't press it. Private windows keep their own list and forget it when they close.
- A certificate error is shown, never downgraded to HTTP.
- Links and redirects a page starts are left as the page sent them: Koru re-issuing them would make
  them the browser's own requests, with SameSite=Strict cookies.
- Local names and addresses (localhost, `.local`, `192.168…`, single-word names) and ports other
  than 80 load as they are. Going back and forward doesn't upgrade.
- On by default: Settings › General or `settings.httpsUpgrade`. Off, `http://` addresses load as typed.
