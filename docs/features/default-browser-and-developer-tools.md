## Default browser and developer tools

- Settings › General shows whether Koru is the default browser, with **Make Default**
  (`app.makeDefaultBrowser`, also in the Koru menu). macOS asks to confirm.
- The Web Inspector is WebKit's own, the same as Safari's: Elements, Console, Sources with the
  debugger, Network, Timelines, Storage, Graphics, Layers and Audit. Chrome's DevTools only work
  with Chrome's engine.
- Right-click › **Inspect Element**, Develop › Inspect Element (⌥⌘I) or ⌘T (`page.inspect`) opens it;
  Develop › Show JavaScript Console (⌥⌘C, `dev.showConsole`) opens it at the console.
- Develop menu: user agent for this site (`userAgent.setForSite`), Empty Caches (⌥⌘E,
  `dev.emptyCaches`), Reload Page.
- Agents read a tab's console with `page.console`: the latest 300 lines and uncaught errors per tab,
  in memory only, filtered by level. Pages that log more than 100 lines a second are cut short,
  also when they write to Koru's console bridge themselves, and each line keeps at most 2,000
  characters (500 for its script name).
- Develop › Responsive Design Mode (⌥⌘R, `dev.responsive`) shows the tab at an iPhone size, centered;
  `device` picks iPhone SE, iPhone Pro Max, iPad or iPad landscape, or `width` and `height`. iPhones also
  get mobile pages (iPhone Safari's user agent). Develop › Disable Caches (`dev.disableCaches`): every
  page loads fresh until you quit (the Web Inspector's Network tab has its own switch while it's open).
- Agents read what a tab loaded with `page.network`: address, type, timing, size, cache and status,
  from the page's resource timing (other sites hide sizes without `Timing-Allow-Origin`).
