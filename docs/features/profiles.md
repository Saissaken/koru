## Profiles

- Each profile has its own cookies, sign-ins and website data (a separate WebKit data store),
  tabs and favorites.
- ⌃1–⌃9 switch, ⌥⇧⌘N creates one. Settings › Profiles renames, changes the symbol or deletes
  (deleting asks first and removes its website data and the page copies of its sleeping tabs).
  ⌘T Rename Profile…, Profile Icon and Delete Profile… do the same (`profiles.rename`,
  `profiles.setSymbol`, `profiles.delete`); agents can't run them.
- Export saves tabs, favorites and the profile's name to a JSON file; import adds it as a new
  profile. Sign-ins and cookies never leave the Mac.
- Sites that always open in a profile: ⌘T "Always Open Site in Profile" on the site, or
  Settings › Profiles. A rule covers subdomains; the most specific one wins. Clicked links,
  typed addresses and links from other apps (Koru as default browser) open in a new tab of that
  profile and switch to it. Searches, popups such as sign-in windows and agents' tabs stay where
  they are. A popup that closes itself, like a sign-in window when it's done, closes only
  its tab and returns to the page that opened it. Rules live in `SiteProfileRules.json`; deleting a profile drops its rules.
- Apps whose links open in a profile, like Arc's Air Traffic Control: ⌘T "Always Open Links from
  App in Profile" after opening a link from it (Slack, Mail, Messages…), or Settings › Profiles ›
  Add App. Koru learns the sending app from the link's Apple event. A site's rule wins over the
  app's. Stored in the same file.
