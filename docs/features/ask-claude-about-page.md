## Ask Claude about this page

- ⌘T › **Ask Claude About This Page** (`agents.askAboutPage`) opens a new chat in the Claude app
  with the page's title and address already typed. Type your question there and send it. From
  the `koru` CLI, `question` adds the question at the end.
- When the Claude app is connected to Koru (⌘T › Connect Agent), the tab is also shared with
  agents (as `agents.shareTab` does) and the message tells Claude the tab's id, so Claude reads
  the page through Koru's `page_read` tool, signed-in content too. Stop Sharing Tab with Agents
  takes it back.
- No API key and no AI inside Koru: Claude answers in its own app, with your account.

### Limits

- Koru is an MCP server: it can't start a chat or send a message in Claude by itself (MCP
  servers only answer the app's calls). So Koru opens Claude's documented
  `claude://claude.ai/new?q=` link, which fills in the message box. Nothing is sent until you
  press Return in Claude.
- Only the Claude desktop app. Without it, the message is copied to the clipboard instead.
- Claude cuts that link's text at about 14,000 characters; Koru keeps the message under 12,000
  and shortens the question if it has to.
- Private windows, and tabs outside the profile agents work in, are never shared: the message
  has the title and address only, and Claude can't read the page.
- Not offered to agents: an agent already reads the page with `page.read`.
