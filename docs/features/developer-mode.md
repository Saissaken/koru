## Developer mode for localhost

- Pages served from this Mac (`localhost`, `127.0.0.1`, `[::1]`, `*.localhost`, `*.test`) get an
  orange border around the page and, by the address, their whole address with the port (never
  a user name or password in it).
- Beside it: a red count of the console errors since the page last loaded (click it for the console),
  device sizes (iPhone, iPad and back to the full window, as responsive design mode), and a QR
  code that opens the page on a phone on the same Wi-Fi, with this Mac's network address in
  place of localhost. The dev server must listen on the network for the phone to reach it.
- Other addresses on your network, like a router's page, are left alone. On by default;
  `dev.mode` ("Developer Mode for Localhost" in ⌘T) turns it off or on.
