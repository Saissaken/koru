## Crash reports

- macOS delivers crash and hang diagnostics through MetricKit, usually the day after. Koru keeps
  the last 20 in its own container, with versions, the kind of failure and the call stack only:
  no addresses, titles, page content, file paths or profile names.
- Freezes show up right away: while Koru is the active app, a background queue checks about once a
  second that the main thread answers. One that takes half a second or more is kept as a report
  like "Freeze 1.2 s after tabs.open" (at most 10 a launch, no call stack; macOS's own report with
  the stack follows a day later), logged, and marked as a "Freeze" signpost for Instruments.
- ⌘T **Show Crash Reports** (`diagnostics.list`) lists them. **Report a Crash**
  (`diagnostics.share`) opens a new GitHub issue filled in with one report, for you to read and
  submit; nothing is sent by itself. **Delete Crash Reports** (`diagnostics.clear`).
- Settings › Privacy lists the same reports, newest first: open one to read its full text, Share
  runs `diagnostics.share` for it, and Delete All runs `diagnostics.clear`.
