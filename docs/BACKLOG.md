# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

## Now

1. **Page tools for agents.** Click, type, scroll and screenshot in the agent's tab, so agents
   can use sites, not only read them. Commands: `page.click`, `page.type`, `page.scroll`,
   `page.screenshot`, `page.find`.

## Next

- **Agent profile sign-ins.** Copy chosen sites' sign-ins from your profile into the agent
  profile, so agents can use them without seeing the rest.
5. **ChatGPT.** Needs a remote MCP endpoint; maybe through a tunnel the user turns on.
6. **History.** Searchable from the command bar. Commands: `history.search`, `history.clear`.
7. **Page tools in iframes and shadow DOM.** `page.find`, `page.click`, `page.type` and
   `page.scroll` reach only the main frame today.

## Later

- Liquid Glass in the main window sidebar: glass address pill, favorites and profile buttons
  (`GlassEffectContainer`), tab drag feedback with haptics.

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

- Liquid Glass: built with the macOS 26 SDK, glass command bar and cards, Settings back and forward.
- Design guide ([DESIGN.md](DESIGN.md)) and how Arc, Dia, Zen and Safari do it ([research/BROWSERS.md](research/BROWSERS.md)).
- Every action is a command, in ⌘T ([COMMANDS.md](COMMANDS.md)).
- MCP server, `koru` command line, Connect Claude / Claude Code / Codex, background agent
  tabs with Follow and Stop, `page.read`.
- Ad blocker: EasyList and EasyPrivacy as WebKit content rules, `adblock.toggleForSite`,
  `adblock.status`.
- Release notes: `RELEASE_NOTES.md`, "What's New" in the app, GitHub release bodies.
- Settings like System Settings: searchable sidebar of panes, scrolling form, `settings.open pane=…`.
- Split view: two tabs side by side (`split.open`, `split.close`, `split.swap`, `split.focusOther`).
- Page tools for agents: `page.find`, `page.click`, `page.type`, `page.scroll`,
  `page.screenshot`.
- Agent profile: agents work in a profile of their own, apart from yours (`agents.profile`).

## Not planned

- A mini window for links opened from other apps.
- Sync. Profiles move between Macs with export and import.
