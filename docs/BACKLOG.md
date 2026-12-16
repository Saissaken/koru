# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

## Architecture and performance

From [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md) (plans in its section 4) and
[PERFORMANCE.md](PERFORMANCE.md). Big refactors wait until few PRs are open.

- **Faster typing in ⌘T.** Cache normalized tab and command text; target 4 ms a keystroke with
  500 tabs (`core.commandBar.keystroke.500tabs`, now about 9 ms).
- **Command specs (AR-01, AR-02, AR-03).** One spec per command with its own `run`; agent rules
  from the context, not a second switch. Then the missing commands (`page.stop`, profile rename
  and delete, revoke one agent). Start when no command PR is open.
- **Saving (AR-06).** One debounced, off-main save coordinator with a schema version; never
  replace an unreadable `Profiles.json`; keep the readable tabs when one is bad.
- **Finer observation (AR-05).** Page-load progress must not rebuild the window layout or every
  sidebar row.
- **Split BrowserModel (AR-09)**, then **FeatureKit extension points and ad-block rules out of
  core (AR-10, AR-11)**, then **more than one window (AR-08)**.
- **Localization pipeline (AR-04).** String Catalog, `defaultLocalization`, `bundle: .module`.
- **Small fixes that touch no busy files:** AR-07, AR-14, AR-15, AR-16, AR-20, AR-23, AR-24,
  AR-26, duplications D1-D5 and D13.
- **Security:** commit `Package.resolved` to pin Sparkle; fuzz tests for the filter list and MCP
  parsers ([SECURITY_CHECKS.md](SECURITY_CHECKS.md)).
- **Benchmarks:** Release build for the app run, launch restoring 50 tabs, web content memory,
  scrolling smoothness, signposts in the real flows.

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
