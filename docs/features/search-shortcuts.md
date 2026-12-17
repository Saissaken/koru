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
  "Tab to search …". Tab empties the field behind a "Search amazon.com" label, and what you type
  searches that site. Delete on the empty field or Esc goes back.
- Sites teach their own search, with nothing to set up: search once with a site's own search
  box and ⌘T learns it, named after the site ("etsy" for etsy.com). Only a search you sent with
  a key or a click, from an https form that sends to the same site, without a password field;
  hidden fields are left out, and never in a private window or on shared hosting like github.io.
- Learned sites are used only after Tab: "etsy mug" with Return stays a search with your search
  engine. A shortcut you have for the site wins. Up to 200 sites per profile, in
  `SiteSearches.json`, cleared with the history; `searchShortcuts.list` shows them last and
  `searchShortcuts.remove` forgets one.
