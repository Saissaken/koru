## Developer mode for localhost

- Pages served from this Mac (`localhost`, `127.0.0.1`, `[::1]`, `*.localhost`, `*.test`) get an
  orange border around the page and, by the address, their full address with the port.
- Beside it: a red count of the console errors logged in the tab (click it for the console),
  device sizes (iPhone, iPad and back to the full window, as responsive design mode), and a QR
  code that opens the page on a phone on the same Wi-Fi, with this Mac's network address in
  place of localhost. The dev server must listen on the network for the phone to reach it.
- Other addresses on your network, like a router's page, are left alone. On by default;
  `dev.mode` ("Developer Mode for Localhost" in ⌘T) turns it off or on.
