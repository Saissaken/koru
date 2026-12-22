## Split view

- Two to four tabs side by side in the page area, each in its own rounded card.
- ⌘\\ opens it with the tab you used last (or ⌘T → "Split View"). ⌥⌘\\ closes it. Click a card,
  or press ⌃⌘\\ (`split.focusOther`), to focus the next one. `split.swap` shows the tabs in the
  opposite order.
- More tabs, up to four: drag a tab from the sidebar to the left or right edge of a card, or to
  a gap between cards; a tinted area shows where it will go. Or ⌥-click a tab in the sidebar, or
  ⌘T → "Add to Split View" (`split.add`). Without a split on screen, these start one.
- Resize: drag a gap between cards, or press ⌃⌥⌘← / ⌃⌥⌘→ to move the gap beside the focused
  card by 5 % (`split.resize`). Double-click a gap, or run `split.resize` without a place, to
  give every card the same width. A card never gets narrower than 20 % beside one other card,
  10 % in four.
- Hovering a gap shows a small grip in it. While dragging, a Force Touch trackpad ticks when the
  two cards beside the gap reach the same width (the middle, with two cards). Widths changed from
  the keyboard or evened out slide into place (no sliding with Reduce Motion).
- Right-click a tab › Open in Split View shows it beside the current one, replacing a split.
- Right-click a link › Open Link Beside (`split.openLinkBeside`) opens it in a new tab right next
  to the page you clicked in: added to the split on screen, or a new split of the two. With four
  tabs on screen it says the split is full. Only http and https links.
- Sync Scrolling (`split.syncScroll`) keeps the split on screen scrolled together: scrolling one
  page scrolls the others to the same fraction of their height, at most once a frame. Run it
  again to stop. It belongs to that split and is saved with it; a new split starts without it.
- Selecting another tab shows it alone; selecting a split tab brings the split back. Closing a
  tab of the split gives its width to its neighbor; with one tab left, the split ends.
- Every visible tab stays awake (no hibernation). The split is saved with the profile's tabs;
  splits saved by older builds open as before.
- The split commands are user-only: agents can't change your screen.
