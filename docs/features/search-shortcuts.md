## Search shortcuts

- Type a keyword, a space and a search in ⌘T to search one site: "yt cats" searches YouTube,
  "gh koru" GitHub. The site's search is the first row; Return opens it. The plain search with
  your search engine stays in the list. Also works in `tabs.open` and the `koru` CLI.
- Built in: `yt` YouTube, `gh` GitHub, `wiki` Wikipedia, `maps` Google Maps, `amazon`, `reddit`,
  `imdb`, `ddg` DuckDuckGo, `mdn` and `npm`. Keywords are never common words, so "a dog" is
  still a plain search.
- Settings › General › Search shortcuts lists them: add your own with a keyword and an address
  with `%s` where the search goes, edit one, or remove any, built-in ones too
  (`searchShortcuts.add`, `searchShortcuts.remove`, `searchShortcuts.list`). A built-in shortcut
  added in a later Koru reaches you unless you removed that keyword.
- A site's search is a visit to that site, so "Always open in profile" rules apply to it.
- Koru contacts nothing while you type a shortcut: the row shows a magnifying glass, not the site's icon.
- Tab starts a site search: type a keyword or a site ("amazon", "yt", "etsy.com") and ⌘T shows
  "Tab to search …"; Tab turns it into "amazon ", ready for the words.
- Sites teach their own search, with nothing to set up: search once with a site's own search
  box (a form that sends one typed field in its address) and ⌘T learns it, named after the site
  ("etsy" for etsy.com). Only https forms sending to the same site, never a form with a password,
  never in a private window. Up to 200 sites per profile, kept on the Mac in
  `SiteSearches.json` and cleared with the history. A shortcut you have for the site wins.
