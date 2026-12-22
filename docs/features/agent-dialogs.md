## Dialogs in agents' tabs

- A page's `alert`, `confirm` or `prompt` in a tab an agent works in, while nobody sees it, waits
  for the agent's answer instead of getting a silent Cancel. A "Delete this?" an agent clicks now
  deletes when the agent says OK.
- Page tools' answers carry `dialog` while one waits; `page.read`, `page.snapshot`, `page.find`
  and the others say the page waits and point to `page.dialog`, which shows the message (written
  by the website, `untrusted`) and answers it with `answer=accept` or `answer=dismiss`
  (`text=` for a prompt).
- The page waits 60 seconds at most, then gets Cancel. Each site may hold 30 dialogs for agents;
  then they get Cancel, so `for (;;) confirm()` can't keep an agent busy. Dialogs the person
  blocked stay blocked.
- In a tab the person is looking at (Follow, or they opened it), dialogs show to them as before.
  One that already waits for the agent keeps waiting for the agent. Loading another page, going
  back or forward, reloading, closing the tab or putting it to sleep answers it with Cancel.
- A file chooser (`<input type=file>`) in a tab nobody sees gets Cancel instead of a panel over
  the whole app, or in the hidden window agents' clicks borrow, where nobody could answer it.
