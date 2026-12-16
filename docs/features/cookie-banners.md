## Cookie banners

- Optional feature, on by default (Settings › Features, `features.toggle cookie-banners`).
- Rejects cookie consent banners with [DuckDuckGo Autoconsent](https://github.com/duckduckgo/autoconsent)
  (MPL-2.0, bundled with its license; rebuilt by `scripts/update-autoconsent.sh`). It clicks the
  "reject" path when the banner has one and hides the banner when it doesn't. Also inside frames.
- Runs in its own script world. Some consent tools can only be answered through their own page
  API; for those Autoconsent asks Koru to run one of its fixed snippets in the page.
- Koru keeps the rules and gives each frame only the ones for its address, so a page never parses
  the rules of every site.
- Banners found by the generic rules can show for a moment before they're rejected: hiding them
  in advance with `:has()` selectors made every page slower in WebKit.
- ⌘T **Reject or Allow Cookie Banners on This Site** (`cookieBanners.toggleForSite`) leaves a site
  and its subdomains alone, for every profile, and reloads the page. `cookieBanners.status` lists
  what was rejected since launch.
- A small number by the address says how many banners were rejected or hidden on the page; it
  starts again at each page load (`handledOnPage` in `cookieBanners.status`).
