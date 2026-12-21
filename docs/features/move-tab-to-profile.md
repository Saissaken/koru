## Move a tab to another profile

- Drag a tab from the sidebar onto another profile's icon at the foot of the sidebar, like Arc:
  the icon lights up, and letting go opens the page again in that profile, with its sign-ins,
  and closes it here. Pinned tabs drag there too. ⇧⌘T in the first profile still reopens it.
- The name you gave the tab goes along; its folder doesn't. Private tabs stay in the private window.
- Same from the `koru` CLI and MCP: `tabs.moveToProfile` with a `profile` (id or name) and a tab
  `id` (default: the current tab). Several picked tabs move with `tabs.moveSelected`
  ([Select several tabs](select-several-tabs.md)). Agents can't move tabs between profiles.
