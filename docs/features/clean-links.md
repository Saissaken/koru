## Clean links

- Tracking parameters come off every address before it loads: ad click ids (`fbclid`, `gclid`,
  `msclkid` and others, listed in `LinkTracking.swift`)
  and campaign tags (`utm_*`). Back and forward keep what was there.
- **Copy Link** (⇧⌘C, `tabs.copyLink`) copies the address without them too, even when the page
  added them after it loaded.
- A site that breaks without them can keep them: the lock's site settings or Settings › Websites
  (**Clean Links**: Allow or Block), or ⌘T **Keep or Remove Tracking in Links to This Site**
  (`site.cleanLinks`). The choice is per site and profile, and counts from the next load.
  Agents can't change it.
- The page's own right-click **Copy Link** copies the link without them too, unless the link's
  site is set to keep them.
