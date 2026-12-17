| Id | Arguments | What it does |
|---|---|---|
| `site.info` | `id?` | Connection security, certificate and cookie count of a tab's site; shows the site popover |
| `site.certificate` | | Shows the current site's certificate in the system viewer |
| `site.visitAnyway` | | Opens the current site although its certificate isn't valid, for that certificate until Koru quits; never for sites that must use HTTPS (HSTS). Not for agents |
| `site.continueOverHTTP` | | Opens the current site over HTTP after Koru found it has no secure connection, for that site until Koru quits. Not for agents |
| `site.clearData` | | Deletes the current site's cookies and data in this profile, then reloads |
| `site.zoom` | `level` | The current site's zoom in percent, in every tab and next time; 100 forgets it (you only) |
| `site.javascript` | `site?`, `enabled?` | Turns JavaScript off or on for a site (default the current one, toggled), remembered in the profile; reloads the page. Not for agents |
| `site.cleanLinks` | `site?`, `enabled?` | Keeps or removes tracking parameters (`utm_*`, `fbclid`…) in links to a site when they open or are copied (default the current one, toggled), remembered in the profile. Not for agents |
| `site.hiddenElements` | `site?` | The CSS selectors hidden on a site with Hide an Element, oldest first; default the current site |
| `site.unhideAll` | `site?` | Shows everything hidden on a site again, at once in open tabs; default the current site (the lock's Show All, you only) |
