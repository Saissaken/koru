## Hide an element

- View › Hide an Element… (or ⌘T › Hide an Element, `page.hideElement`) shows a picker over the
  page: the element under the pointer is highlighted, a click hides it. ↑ picks the box around it
  and ↓ goes back; Esc cancels. Clicks while picking never reach the page.
- What you hide stays hidden on that site from then on, in every tab and after a restart. It's
  hidden with a style rule from the first moment the page loads, so it doesn't flash.
- Koru names the element with a short CSS selector: its id when it has a stable one, else a path
  of tags, a few classes and positions. Ids and classes with long numbers or state words like
  `active` are skipped, since they change between visits.
- The lock shows how many elements are hidden on the site; Show All (`site.unhideAll`) brings them
  back at once, without a reload. `site.hiddenElements` lists the selectors.
- `page.hideElement selector=…` hides what a CSS selector matches, for the command line. People
  only: agents can list what's hidden but can't hide or show elements.
- Sites are named like site permissions: the host, with its port when it isn't the default, so
  `www.example.com` and `example.com` keep their own lists. At most 100 a site; the oldest goes.
- The list and the picker run in Koru's own script world, so pages can't see or change them. Not
  in private windows, so they never leave a site behind. Settings › Features › Hide elements
  turns it off.
