## Watch a page

- Koru checks a page for you and sends a macOS notification when something you asked for happens:
  ⌘T "Watch This Page for Changes", or type "watch" and a condition, like "watch price below 80",
  "watch back in stock", "notify me when it says 'Tickets on sale'" (`watch.add`). Without a
  condition, any change counts. Clicking the notification opens the page.
- Clear conditions are read by rules, with no AI: a price that drops, rises, changes, or goes below
  or above an amount (in $, €, £, ¥ and other currencies, either decimal style), back in stock, or
  text that appears. Anything else, like "a new episode is out", is judged by Apple's on-device
  model (macOS 26 with Apple Intelligence), only when the page changed; the page text is never sent
  anywhere. Without the model, any change counts for those.
- A watch with a condition stops once it's met; one without keeps telling you about changes.
  `watch.list` says when each page was last checked; ⌘T "Stop Watching …" ends one; "Check Watched
  Pages Now" (`watch.check`) doesn't wait.
- Settings › Websites lists every watched page with its condition and when it was last checked,
  with a minus button to stop watching it (`watch.remove`) and Check Now (`watch.check`).
- Light on the battery: macOS schedules the checks (every 15 minutes at most, later on battery or
  when the Mac is busy). Each page is checked every hour by default (`everyMinutes`, 15 to 1440),
  loads once in a hidden, silent web view with the profile's sign-ins, gives up after 30 seconds and
  is thrown away. Pages that fail are retried less often. Clocks and "5 minutes ago" lines don't
  count as changes. At most 50 watches.
- Checks run only while Koru is open. Pages that came due while it was closed are checked about
  20 seconds after it opens. Checking with Koru closed would need a separate helper that macOS
  starts at login, signed with a Developer ID and able to use Koru's sign-ins; Koru doesn't have one.
- Agents can watch pages too (`watch.*`), in the agent profile. Private windows can't watch pages.
