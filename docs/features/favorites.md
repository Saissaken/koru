## Favorites

- A grid of up to 12 sites above the tabs, per profile. ⌘D adds or removes the current site; with
  the grid full, a toast says to remove one first.
- Clicking a favorite switches to its open tab if there is one, otherwise opens it. A dot under
  the icon shows its tab is open, a spinner that it's loading (not while the sidebar is hidden or
  its window covered, minimized or on another Space). Resting the pointer on one shows its
  title and site above it after 0.3 s, sooner than a tooltip, on the same glass label as the
  profiles' names: over everything else in the sidebar and never past its edges.
- Favorites go home: once its tab has wandered off to another page, clicking the favorite you're
  on takes it back to the page you saved. ⌘T › Go Back to Saved Page (`favorites.resetToSaved`)
  does it from any tab. Switching to a favorite from another tab keeps your place.
- Right-click › Remove from Favorites, or `favorites.remove`, removes one. So does dragging it down
  out of the grid, into the tabs, as in Arc: it fades once it's far enough, and letting go removes it.
- A favorite owns its tab, like a pinned tab: the tab lives in the tile and not in the tab list,
  so it never shows twice. Adding a favorite from a tab moves that tab into the tile; an open tab
  on the same site is taken over on the first click. Removing the favorite puts the tab back in the list.
- Drag a tab up out of the list to make it a favorite: the favorites light up, the tab turns into a
  tile under the pointer and a caret shows where it will land. Pages already in favorites, new tabs
  without a page and a full grid (12) aren't taken.
- With no favorites yet, one dashed tile says "Drag a tab here" with the ⌘D key; it is the drop
  target, and a click adds the current tab. Private windows, which can't add favorites, don't show it.
