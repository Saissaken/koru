## Clear website data when Koru quits

- Settings › Websites › Clear cookies and website data when Koru quits, or ⌘T › Clear Website
  Data When Koru Quits (`privacy.clearOnQuit`). Off by default.
- On quit, Koru removes cookies, storage and cache of every profile and every container, also
  profiles you didn't open this time, then quits. If WebKit takes more than 10 seconds, Koru
  quits anyway and the rest stays until the next quit.
- Sites you keep stay signed in: ⌘T › Keep This Site's Data When Koru Quits (`privacy.keepSite`)
  on the site, or Keep Data for the site in Settings › Websites, where Stop Keeping takes a site
  off. Kept sites count for every profile. WebKit stores a whole domain together, so keeping
  `mail.google.com` keeps `google.com`'s data.
- Tabs, history and favorites stay. Private windows keep nothing anyway.
