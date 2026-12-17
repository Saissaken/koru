## Duplicate tabs

- Opening a page in a new tab from ⌘T (or `tabs.new`, `tabs.open` with `newTab`) when a tab
  already shows it goes to that tab instead of opening it twice. Two addresses are the same page
  when they differ only in http or https, "www.", a trailing slash or the #fragment.
- Close Duplicate Tabs (`tabs.closeDuplicates`, in ⌘T) keeps one tab of each page: the current
  one, else a pinned one, else the one used last. Pinned tabs and the tabs agents work in are
  never closed. ⌘Z brings the rest back.
- Links a page opens in a new tab still open a new tab, like every browser.
