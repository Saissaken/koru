## Agents (MCP)

- Claude, Claude Code and Codex connect from Settings › Agents or ⌘T **Connect …**, and then
  can run every command an agent may run: open, read and close tabs, go back, list favorites…
- Agents work in their own background tabs, marked ✦. Your tab never changes under you, and a
  window that shows no tab keeps showing none: only Follow puts an agent's tab on screen.
  Relaunching too: a window saved with no tab selected shows your first tab, or none.
  Those tabs run at full speed while off screen, but only while an agent works: about a minute
  after the last agent command they're throttled like your own background tabs, and run again
  when an agent starts. Popups they open are throttled like any other tab.
- **Follow** shows what the agent does, live. **Stop** pauses it until you resume. Revoking one
  app (`agents.revoke`) or disconnecting all asks first when you click it; agents and CLI don't.
- **Only their tabs.** Agents see and use only the tabs they opened (and the pages those open)
  and the tabs you hand them with ⌘T **Share Tab with Agents** (`agents.shareTab`). Your other
  tabs don't appear in `tabs.list`, and reading, clicking or typing in them is refused, so a page
  that tricks an agent can't reach your signed-in tabs. **Stop Sharing Tab with Agents** takes a
  tab back. Closing a tab ends its sharing.
- **Several agents at once.** Each connection gets its own tab, so Claude Code and Codex (or two
  Claude Code windows) work side by side without stepping on each other. The line above the
  profiles says "2 agents working"; **Follow** shows the one that acted last; **Stop** pauses all.
- **Agent profile.** Settings › Agents › **Agents work in** (or ⌘T **New Profile for Agents**)
  gives agents a profile of their own: their tabs, cookies and sign-ins stay there, and yours
  stay out of reach. It keeps a ✦ in the profile switcher; **Follow** switches to it. Default:
  the active profile.
- **Shared sign-ins.** Nothing is shared by default. Settings › Agents › **Sign-ins agents can
  use** (or ⌘T **Share Sign-In with Agents** on the site, `agents.shareSignIn`) picks sites whose
  cookies are copied from one of your profiles into the agents' profile, so agents are signed in
  there and see nothing else. A site covers its subdomains (`github.com` covers `api.github.com`),
  but not its parent domain: when a sign-in lives on the parent (Google's on `google.com`), share
  that. The copy is refreshed when agents start working, when their profile changes and with
  **Sync Now** (`agents.syncSignIns`); signing out in your profile signs them out at the next sync.
  **Stop Sharing** (`agents.unshareSignIn`) deletes those cookies from the agents' profile. Only
  you can share or stop sharing; no command returns cookie values. Only cookies are copied: local
  storage and IndexedDB aren't, so a few sites that keep their sign-in there won't carry over.
  The list lives in `SharedSignIns.json`; deleting a profile drops the sites shared from it.
- Agents can find, click, type into and scroll page elements, press keys (Enter, Tab, arrows,
  shortcuts like cmd+a), wait for something to show or go away, and take screenshots, in their
  background tabs, without taking focus or moving your view. They reach inside iframes, also
  from other sites (like cookie banners), and inside web components' open shadow roots.
- Reaching iframes costs pages nothing extra: each frame says it's there from the script world
  Koru's page signals already use, and the agents' own world is made only in a frame a tool
  works in. It works on pages loaded before, from ⌘T and the CLI too.
- Clicks and typing are real input where WebKit takes it, so sites that ignore made-up events
  respond. Koru checks each one landed, and falls back to events made in the page otherwise.
- Agents never see what a password field holds.
- Agents see a page as a short outline with refs to act on (`page.snapshot`) or its text
  (`page.read`), a slice at a time, so a long page doesn't fill their context. Text a person
  can't see, where instructions hidden for agents tend to be, is left out, and what the page
  says comes marked as the website's, not yours.
- Local only, one token per app, revocable. Details: [COMMANDS.md › MCP server](../COMMANDS.md#mcp-server).
- **ChatGPT** connects from ⌘T **Connect ChatGPT** through a Cloudflare quick tunnel you start
  in Terminal (`cloudflared`, no account). Koru copies the connector address, with a secret in
  it, and Settings › Agents shows it with two warnings: anyone with the address can control the
  agent profile, and Cloudflare can see the traffic. Off by default; turns off after an hour, on quit, or with **Disconnect ChatGPT**.
  Details: [COMMANDS.md › ChatGPT](../COMMANDS.md#chatgpt).
