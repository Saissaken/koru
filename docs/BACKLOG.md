# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

## Now

1. **Agent profile.** A profile agents use by default, with its own tabs, so they never touch
   yours; optionally sharing sign-ins.
2. **Quiet updates.** Download and install in the background; a small "Restart to Update" in
   the sidebar instead of a dialog. Never restart on its own.
3. **Whole window for the page.** No title bar: the traffic lights sit in the sidebar next to
   back, forward, reload and the sidebar toggle, like Arc. No black band in full screen.
   Dragging inside the sidebar never moves the window.
4. **Drag and drop.** Reorder tabs, favorites and profiles by dragging, with haptic feedback on
   the trackpad. The new-tab button stays above the tabs, always visible.
5. **Favorites open once.** Clicking a favorite goes to its tab; it never adds a duplicate tab.
6. **Looks like macOS.** Settings, sidebar and panels follow current macOS design (System
   Settings layout, Liquid Glass materials, SF Symbols in colored tiles), checked against
   Apple's own screenshots.
7. **Web compatibility.** A current user agent that sites accept (Safari's current version, with
   an option to present as Chrome or Firefox per site); pages that fail show an error page with
   the reason and Try Again, never a blank page. Commands: `site.userAgent`.
8. **Site info.** Clicking the lock shows the connection, the certificate, and per-site
   permissions and settings. It must not select the page.
9. **Safety prompts and gestures.** Confirm ⌘Q when tabs are open (setting to turn it off);
   setting to turn off swipe back and forward. Tab back/forward history survives a restart.

## Next

10. **ChatGPT.** Needs a remote MCP endpoint; maybe through a tunnel the user turns on.
11. **Page tools in iframes and shadow DOM.** `page.find`, `page.click`, `page.type` and
    `page.scroll` reach only the main frame today.
12. **Security page in the docs.** What WebKit sandboxes (each site in its own process), what
    Koru's app sandbox and entitlements allow, and what's next.

## Later

- Chrome extensions (`WKWebExtensionController`).
- Apple Passwords and passkeys. Needs an Apple Developer account and Apple's browser
  entitlement; blocked until then.
- Sites that always open in a given profile.
- Cookie banner rejection, reader mode, per-site settings.
- Ad blocker: count of blocked requests per page (needs a WebKit callback, or a script that counts).
- Show the sidebar by pushing the pointer to the edge.
- Downloads panel.
- Trusted (native) input events for page tools, for sites that check `isTrusted`.
- ⌘T **Copy Screenshot of Page** for users, built on `page.screenshot`.

## Done

- History per profile, in ⌘T, `history.search`, `history.clear`.
- Every action is a command, in ⌘T ([COMMANDS.md](COMMANDS.md)).
- MCP server, `koru` command line, Connect Claude / Claude Code / Codex, background agent
  tabs with Follow and Stop, `page.read`.
- Ad blocker: EasyList and EasyPrivacy as WebKit content rules, `adblock.toggleForSite`,
  `adblock.status`.
- Release notes: `RELEASE_NOTES.md`, "What's New" in the app, GitHub release bodies.
- Settings like System Settings: searchable sidebar of panes, scrolling form, `settings.open pane=…`.
- Split view: two tabs side by side (`split.open`, `split.close`, `split.swap`, `split.focusOther`).
- Command bar puts the cursor in the search field when it opens.
- Page tools for agents: `page.find`, `page.click`, `page.type`, `page.scroll`,
  `page.screenshot`.

## Not planned

- A mini window for links opened from other apps.
- Sync. Profiles move between Macs with export and import.
