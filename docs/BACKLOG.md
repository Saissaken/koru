# Backlog

Ordered by priority. The top item is what's being built now. Each item lists the commands it
adds, because everything must work from the command bar and for agents
([COMMANDS.md](COMMANDS.md)).

## Now

1. **MCP server and `koru` command line.** Pairing, local-only, every command as a tool.
   See the design in [COMMANDS.md](COMMANDS.md#mcp-server-next).
2. **Connect to Claude or Codex.** A button in Settings and `agents.connect`, which writes the
   client's MCP config.

## Next

3. **Ad blocker.** EasyList and EasyPrivacy compiled to WebKit content rules, updated with the
   app. Commands: `adblock.toggleForSite`, `adblock.status`.
4. **Split view.** Two tabs side by side. Commands: `split.open`, `split.close`, `split.swap`.
5. **Agent profile.** A profile agents use by default, with your sign-ins and its own tabs.
6. **Page tools for agents.** Read the page as text, click, type, screenshot, so agents can
   use sites, not only open them. Commands: `page.read`, `page.click`, `page.type`, `page.screenshot`.
7. **History.** Searchable from the command bar. Commands: `history.search`, `history.clear`.

## Later

- Chrome extensions (`WKWebExtensionController`).
- Apple Passwords and passkeys. Needs an Apple Developer account and Apple's browser
  entitlement; blocked until then.
- Sites that always open in a given profile.
- Cookie banner rejection, reader mode, per-site settings.
- Show the sidebar by pushing the pointer to the edge.
- Downloads panel.

## Not planned

- A mini window for links opened from other apps.
- Sync. Profiles move between Macs with export and import.
