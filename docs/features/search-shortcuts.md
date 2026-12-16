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
