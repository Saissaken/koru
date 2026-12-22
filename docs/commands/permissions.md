| Id | Arguments | What it does |
|---|---|---|
| `permissions.list` | | Sites of the active profile and what each may use (agents) |
| `permissions.set` | `permission`, `decision?`, `site?` | Allows, blocks (`deny`) or resets (`ask`) `camera`, `microphone`, `location`, `notifications`, `screen-sharing`, `popups`, `autoplay`, `javascript` or `clean-links` for a site; default the current one, toggled |
| `permissions.reset` | `site?` | Forgets every choice for a site, so it asks again |
| `permissions.reviewRequest` | | Asks you about the location or notifications request waiting by the address, from a site that asked without a click |
| `permissions.answerRequest` | `allow`, `remember?` | Answers the question a site is asking in the current tab: Allow (`true`) or Don't Allow; remembered for the site unless `remember` is false |
| `permissions.openBlockedPopUp` | `url?` | Opens in a new tab a pop-up the page on screen tried to open without a click; default the newest |
