## Duplicate tabs

- Opening a page in a new tab from ⌘T (or `tabs.new`, `tabs.open` with `newTab`) when a tab
  already shows it goes to that tab instead of opening it twice. Two tabs show the same page
  when their addresses differ only in http or https, "www.", a trailing slash or a #fragment
  that isn't an app's route (`#/inbox` is a page of its own), and they're in the same container.
  A site a profile rule sends to another profile still opens there.
- Close Duplicate Tabs (`tabs.closeDuplicates`, in ⌘T) keeps one tab of each page: the current
  one, else a pinned one, else the one used last. Pinned tabs and the tabs agents work in are
  never closed. ⌘Z brings the rest back.
- Links a page opens in a new tab still open a new tab, like every browser.
