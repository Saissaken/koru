## A proxy for each profile

- Each profile can send its pages, and its containers' pages, through its own HTTP (CONNECT) or
  SOCKS5 proxy, for example work traffic through the office. Settings › Profiles › Proxy edits
  it; ⌘T "Set Profile Proxy" (`profiles.setProxy`) and "Remove Profile Proxy"
  (`profiles.clearProxy`) do the same. Without one, a profile uses the Mac's network settings.
- A user name is kept with the profile; its password only in the Keychain ("Koru Proxy"), and it
  leaves the Keychain when the proxy is removed or the profile deleted. Saving with an empty
  password keeps the one already saved.
- When the proxy can't be reached, pages fail to load: Koru never falls back to a direct
  connection. Koru's own requests for the icons of the profile's sites go through the proxy too.
- What it can't do, with WebKit's public API (privacy audit P-4, ZZ-3):
  - HTTP/3 and WebTransport connections go straight to the site, so a proxy doesn't hide your
    address. A VPN, which tunnels everything, is the private option.
  - A change reaches new connections at once; a site already connected keeps its old connection
    until Koru restarts.
  - No DNS-over-HTTPS per profile: WebKit has no resolver per data store, so DNS goes through
    macOS.
  - Private windows use the Mac's settings. Agents use the proxy of the profile they work in,
    and can't set or remove one.
