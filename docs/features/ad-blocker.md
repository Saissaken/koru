## Ad blocker

- Optional feature, on by default (Settings › Features, `features.toggle adblock`).
- Blocks ads and trackers with [EasyList and EasyPrivacy](https://easylist.to), converted to WebKit
  content rules. WebKit applies them before a request is made, with no JavaScript in the page.
- The lists are downloaded on first launch (not bundled; they have their own licenses), kept in
  the app's folder and downloaded again when older than 4 days. Compiled rules are reused at launch.
- Reading, converting, cutting and encoding the lists happen off the main thread. Allowing a site
  compiles every list again (WebKit's exceptions only work inside one list), but reuses the
  encoded lists and doesn't check the exceptions again.
- ⌘T **Block or Allow Ads on This Site** (`adblock.toggleForSite`) turns blocking off for a site
  and its subdomains, for every profile, and reloads the page. `adblock.status` reports the state.
- A small shield and number by the address show about how many ads and trackers were blocked on
  the page; it starts again at each page load (`blockedOnPage` in `adblock.status`). The count is
  an estimate: WebKit doesn't report what its rules block, so a script in the ad blocker's own
  world collects the addresses the page's elements and resource timing ask for, and Koru checks
  them against the lists' plain `||host^` filters. Requests a page's scripts make with `fetch` or
  `XMLHttpRequest`, and path-only filters, aren't counted.
- Hiding rules for every site are kept only when they name a class or an id (`##.ad`, `##div#banner`).
  Others (`##a[href*="ads."]`, `##div > span`) would be tested against every element of every page on
  each change, which made DOM-heavy pages about 30% slower; they still apply on the sites a list
  names. Network blocking, which stops most ads, is unchanged.
- Filters WebKit can't express (scriptlets, extended CSS, regex filters) are skipped. If WebKit
  refuses a rule, the part of the list holding it is dropped and the rest still blocks.
