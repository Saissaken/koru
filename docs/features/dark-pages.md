## Dark pages

- Optional feature, on by default (Settings › Features, `features.toggle`).
- **Automatically darken light pages** (Settings › Features, under Dark pages; `darkPages.auto`, on
  by default): while the Mac is in Dark Mode, a page whose background is light is drawn dark.
  Pages that are already dark, or that switch to dark on their own, stay as they are. The page's
  background is checked when it loads (five points of the screen, by luminance) and again after it
  finishes, for pages drawn by scripts.
- **Dark Mode for This Site** (⇧⌘D, View menu, ⌘T, `darkPages.toggleForSite`): switches the site you're
  on to the opposite of what it shows now, and remembers it: always dark, or never darkened, whatever
  the automatic setting and the Mac's appearance say. It covers subdomains; the most specific
  site wins. The open page changes right away, with no reload (a page opened before Dark pages was on gets the script then), and so do other open tabs of the site.
  `darkPages.resetSite` hands the site back to the automatic setting. The key can be changed in Settings › Keyboard Shortcuts; ⌥⌘D isn't the default because
  macOS keeps it for showing and hiding the Dock.
- Sites found light are remembered for 7 days, so the next visit is dark before the page paints,
  without a white flash. The choices live in `Features/dark-pages/Settings.json`, what was found in
  `Detected.json` (the last 1,000 sites).
- `darkPages.status` tells agents whether the page is dark and why.
- Runs Dark Reader (MIT, bundled minified with its license) in its own script world, so pages can't see it.
  It's only added to pages while one can be dark: the Mac in Dark Mode, or a site set to dark. In Light Mode
  pages load without it; switching the Mac to Dark Mode adds it to open pages without a reload.
