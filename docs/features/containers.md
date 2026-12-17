## Containers

- A container is a set of sign-ins inside a profile. Tabs in it share cookies, local storage and
  the rest of the website data with each other and with nothing else, so a second account of the
  same site sits beside the first without another profile.
- ⌘T › Open in New Container opens the current page in a new container (`tabs.openInContainer`).
  With `container=<name>` it opens in that container, made if nobody has that name yet; `text`
  opens another address or a search.
- Each container gets its own color. Its tabs show a dot of that color in the sidebar, with the
  container's name in the tooltip and for VoiceOver.
- A container's tabs keep it when they sleep, after a restart, when duplicated, when reopened with
  ⇧⌘T, and for links and popups they open.
- `containers.list` lists them; `containers.remove` closes a container's tabs and deletes its
  cookies and website data. Deleting a profile deletes its containers too. Clear Website Data
  clears the containers of the profile as well.
- In a private window, containers live only in memory, like the rest of the window.
- Agents see each tab's container in `tabs.list` and can open tabs in one; only you can remove one.
