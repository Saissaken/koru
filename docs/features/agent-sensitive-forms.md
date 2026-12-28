## Agents ask before paying or signing in

- When an agent's page tool would send a payment form (card fields, `autocomplete="cc-…"`, or a
  payment provider's frame for hosted card fields, like Stripe's or Adyen's) or a sign-in form (a
  password field, `autocomplete="current-password"` or `one-time-code`, or a code field named
  like `otp` or `verification-code`), Koru
  asks you first: "Let the agent send a payment form on shop.example?" or "Let the agent sign in
  on bank.example?". A page an agent reads can tell it to buy or to sign in; only you say yes.
- It covers `page.click` on a form's submit button (or on any button of a form without one),
  `page.type` with `submit`, and `page.press` Enter in a field or Enter or Space on a button, in
  the page and in its frames. A button outside any form counts with the box of fields and frames
  around it, since a script sends those. Koru asks every time.
- Return and the default button answer Don't Send: only a click on Send sends, so a question that
  comes up while you type elsewhere sends nothing. One question at a time; after a Don't Send,
  agents' payment and sign-in sends are refused without asking for a minute.
- With Don't Send, nothing is sent and the tool answers `Refused by the user`, naming the site.
- The `koru` CLI is asked too: it connects as an agent named "Terminal". What you do yourself, in
  the page or from ⌘T, is never asked.
