## Agents ask before paying or signing in

- When an agent's page tool would send a payment form (card fields, `autocomplete="cc-…"`) or a
  sign-in form (a password field, `autocomplete="current-password"` or `one-time-code`), Koru
  asks you first: "Let the agent send a payment form on shop.example?" or "Let the agent sign in
  on bank.example?". A page an agent reads can tell it to buy or to sign in; only you say yes.
- It covers `page.click` on a form's submit button (or on any button of a form without one),
  `page.type` with `submit`, and `page.press` Enter in a field or Enter or Space on a button, in
  the page and in its frames. Koru asks every time.
- With Don't Send, nothing is sent and the tool answers `Refused by the user`, naming the site.
- The `koru` CLI is asked too: it connects as an agent named "Terminal". What you do yourself, in
  the page or from ⌘T, is never asked.
- Card fields in another site's frame (hosted payment fields) count only when the agent sends from
  inside that frame.
