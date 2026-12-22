| Id | Arguments | What it does |
|---|---|---|
| `agents.status` | | Whether agents are working, paused or followed, and each working agent's tab (agents) |
| `agents.follow` | | Shows the agent's tab live; again to stop following |
| `agents.stop` | | Pause Agents: refuses agent commands until you resume |
| `agents.resume` | | Lets agents run again |
| `agents.connect` | `client` | Connects `claudeDesktop`, `claudeCode`, `codex` or `chatgpt` (through a tunnel, for an hour) |
| `agents.disconnect` | | Revokes every agent and turns MCP off |
| `agents.revoke` | `client` | Revokes one connected app by name or id; Settings › Agents asks first |
| `agents.profile` | `profile` | Where agents work: a profile id or name, `new` or `active` |
| `agents.remoteStop` | | Turns off ChatGPT's access; its address stops working at once |
| `agents.remoteStatus` | | Copies ChatGPT's connector address; whether it's on, the address and when it turns off, as JSON |
| `agents.shareSignIn` | `site?`, `profile?` | Copies a site's sign-in (cookies, subdomains too) from your profile into the agent profile; default the current site and the active profile (you only) |
| `agents.unshareSignIn` | `site?` | Stops sharing a site's sign-in and deletes its cookies from the agent profile (you only) |
| `agents.sharedSignIns` | | Shared sites and the profile each comes from as JSON, never cookie values (agents) |
| `agents.syncSignIns` | | Copies the shared sign-ins into the agent profile again; answers with counts |
| `agents.askAboutPage` | `question?`, `id?` | Opens a new chat in the Claude app with the page's title, address and your question, for you to send; shares the tab with agents when Claude is connected (you only) |
| `agents.shareTab` | `id?` | Lets agents read, click and type in one of your tabs; default the current tab (you only) |
| `agents.unshareTab` | `id?` | Takes a tab back from agents, also one they opened; default the current tab (you only) |
