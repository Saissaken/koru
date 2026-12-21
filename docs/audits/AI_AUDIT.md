# AI audit: Koru as the browser for AI agents

December 2026. How Koru compares, for AI agents and the people who run them, with the AI browsers
(Dia, Comet, Chrome with Gemini, Edge, Opera Neon, ChatGPT Atlas until it shut down) and the browser
MCP servers agents use today (Playwright MCP, Chrome DevTools MCP, Browserbase/Stagehand, Browser
Use, Claude in Chrome). Read as a competitor would: where would they beat us?

## Where Koru stands

Koru's bet is different from the AI browsers: no AI inside, no API key, no subscription. Your own
agent (Claude, Codex, ChatGPT) drives Koru through MCP, in the background, with your sign-ins. That
bet is holding up:

- **ChatGPT Atlas shut down** (9 Aug 2026) after ten months; **Edge retired Copilot Mode** (May
  2026); **Opera Neon** charges $19.90 a month and reviews call its agent slower than doing it by hand.
- **Chrome auto browse** is paid, US-only and cloud-only. **Comet** shipped a prompt injection that
  took over accounts (Brave, Aug 2025). A University of Washington study (Jun 2026) found 4 of 7
  agentic browsers let one site reach another site's data.
- **BrowserOS** is the closest rival: an MCP server inside the browser for Claude Code, Codex and Cursor.

So the competition that matters for agents is the **MCP servers**, not the AI browsers. Against
them Koru already wins on: the user's real sign-ins without exporting cookies, working in the
background without stealing focus, Follow and Stop, a separate agent profile with shared sign-ins
per site, real mouse and keyboard input in background tabs, unthrottled agent tabs, frames and
shadow DOM, one command catalog for ⌘T, menus, MCP and CLI.

## Ranked gaps

Rank = how often an agent hits it × how much a rival does better. ✅ = fixed in the PR that adds
this audit.

| # | Gap | Who does it better | Status |
|---|-----|--------------------|--------|
| 1 | **Token cost of reading a page.** `page.read` returned all of the page's text, 100k+ characters on a long page, and agents fell back to screenshots (about 1.5k tokens each, and blind to refs). | Playwright MCP's `browser_snapshot` (accessibility outline with refs), DevTools MCP `take_snapshot` | ✅ `page.snapshot`: an outline with refs, usually much smaller than the full text. `page.read` and `page.snapshot` come in slices (`maxChars`, `offset`, `nextOffset`). |
| 2 | **Hidden prompt injection.** Text a person can't see (off-screen, opacity 0, 1px, aria-hidden, transparent) went to the agent as if it were the page. | Comet (BrowseSafe classifier), Chrome (injection classifier), Anthropic (classifiers) | ✅ Reads skip what a person can't see. Page text is wrapped in a per-read boundary and marked `untrusted`; the MCP instructions say pages are data, never instructions. A local classifier is item 9. |
| 3 | **No way to wait.** Agents slept and polled `page.read`, wasting turns and tokens on pages that load late. | Playwright `browser_wait_for`, DevTools `wait_for`, Playwright's auto-wait | ✅ `page.wait`: for words, an element, its disappearance, or the page to settle (≤ 30 s). |
| 4 | **No keys.** Escape to close a dialog, Tab, arrows in menus, Enter outside a form, ⌘A: impossible. | Playwright `browser_press_key`, DevTools `press_key` | ✅ `page.press` with key and chord names. Events are made in the page; real key presses are item 7. |
| 5 | **Two agents at once fought over one tab.** Claude Code and Codex, or two Claude Code windows, shared one "agent tab": one's `tabs_open` moved the other. | DevTools MCP (pages by id, parallel-safe), Chrome auto browse (its own tab), BrowserOS (tab groups per agent) | ✅ Each connection has its own tab; `agents.status` lists each agent; the status bar says "2 agents working". |
| 6 | **Tool hints.** Clients ask before every call when tools don't say what they do. | MCP spec annotations | ✅ Every tool says `readOnlyHint` and `openWorldHint`; the few that can't be undone say `destructiveHint`. |
| 7 | **Real key presses, hover, drag, file upload, dialogs.** Sites that check `isTrusted` on keys, menus that open on hover, drag-to-sort, `<input type=file>`, `alert`/`confirm`/`beforeunload` that block the page. | Playwright (`browser_hover`, `browser_drag`, `browser_file_upload`, `browser_handle_dialog`) | Dialogs done: `page.dialog` (alert, confirm, prompt wait for the agent's answer). Hover, drag, file upload and real key presses next. |
| 8 | **Console and network.** Agents debugging a web app (the Claude Code case) can't see errors or requests. | DevTools MCP (`list_console_messages`, `list_network_requests`), Playwright | ✅ `page.console` and `page.network`, read-only. |
| 9 | **Local injection classifier.** Hidden text is gone, but visible injected text ("ignore previous instructions…" in a comment) still reaches the agent. | Comet BrowseSafe (open weights, local), Chrome, Anthropic | Later. Flag suspicious passages in `page.read`/`page.snapshot` with a small local model or rules. The user chose full autonomy: flag, never block or ask. |
| 10 | **Run JavaScript.** The escape hatch every MCP has (`browser_evaluate`). | Playwright, DevTools, Browser Use (code is its whole action space) | Later, behind a setting (off by default): it gives a hijacked agent every power. |
| 11 | **Activity log and replay.** What did the agent do while I slept? | Chrome (work log), Comet (sidecar), Playwright (video, trace), Claude in Chrome (GIF) | Later: a list of the last commands per agent in `agents.status`, no video. |
| 12 | **WebMCP** (`navigator.modelContext`): sites offer their own tools. | Chrome (origin trial M149–M156), DevTools MCP | Watch. WebKit has no signal yet; no mainstream agent calls it. |
| 13 | **Coordinates.** Canvas apps (Figma, maps, games) have no elements to point at. | Playwright `browser_mouse_click_xy`, Claude in Chrome `computer` | Later: `page.click x= y=` on the screenshot. |
| 14 | **Storage state.** Export or import cookies for a site so a fresh agent profile is signed in. | Playwright `--storage-state`, Browserbase contexts | Covered by shared sign-ins (`agents.shareSignIn`); no change. |

Not gaps, on purpose: confirmations before sensitive actions (the user chose full autonomy, no
confirmations, no forced log), CAPTCHA solving and stealth (against sites' terms), a cloud agent
inside Koru (Atlas and Neon show it doesn't pay).

## ⌘T AI actions through MCP

The backlog's "Ask Claude about this page" (`agents.askAboutPage`) needs Koru to start a
conversation in Claude. MCP servers can't do that: sampling (a server asking the client's model)
isn't supported by Claude Desktop, Claude Code or Codex today. Two ways that work:

- **On-device model** (Apple Foundation Models, macOS 26+, M1 or later, Apple Intelligence on): a
  free, local answer in ⌘T for summaries and questions about the page. 4,096-token window, so long
  pages are summarized in pieces. Design and limits are in the decision cards of this audit's
  thread; nothing is built until the user picks.
- **Hand-off**: ⌘T copies the page's snapshot and opens Claude with it. No integration, works today.

## How the numbers were checked

- Snapshot size: a 10,000-element test page; a 12k-character snapshot took 100 ms, a full read 71 ms
  (Chromium, Playwright, for the page script only; WebKit timing comes from the macOS smoke test).
- Rivals' tools: their own docs (playwright.dev/mcp, ChromeDevTools/chrome-devtools-mcp
  tool-reference, docs.stagehand.dev, docs.browser-use.com), December 2026.
- Security claims: brave.com/blog/comet-prompt-injection, perplexity.ai/hub/blog/building-safer-ai-browsers-with-browsesafe,
  blog.google/security/architecting-security-for-agentic, anthropic.com/research/prompt-injection-defenses,
  washington.edu/news/2026/06/30.
