# Agent boundary review, 2026-12-17

Follow-up to [SECURITY_AUDIT.md](../SECURITY_AUDIT.md) AGT-2 (agents use only the tabs they
opened and the tabs the user shares) after the features merged since round 1. Method: every
command agents may run, read against its handler.

| ID | Finding | Fix |
|---|---|---|
| AGT-9 (High) | `ai.summarize`, `ai.translate` and `ai.ask` took any tab id and never checked it was the agent's. Ids leak through `tabs.recentlyClosed` plus `tabs.reopen` (same id) or a tab the user shared and then unshared, so an agent could read any signed-in tab. | `pageContent` refuses agents a tab they may not use. |
| AGT-10 (Medium) | `tabs.openInContainer` ran as the user: a tab in the user's profile with a container's sign-ins, `file:` and `data:` addresses, and the user's current address when no text was given. | User-only. |
| AGT-11 (Medium) | `watch.list`, `watch.check` and `watch.remove` covered every profile; `watch.check` loaded each watched page with its profile's sign-ins and returned what changed. | Agents see, check and remove only the watches agents added (`PageWatch.addedByAgent`). |
| AGT-12 (Medium) | `downloads.list`, `cancel`, `resume` and `clear` covered every download, private-window ones included (addresses and paths). | Agents list, cancel and resume only the downloads they started; `downloads.clear` is user-only. |
| AGT-13 (Low) | `profiles.move` reordered the user's profiles. | User-only. |

Open, Low: `darkPages.toggleForSite` and `site.hiddenElements` without `site` act on the user's
selected tab and name its site; `containers.list` names the active profile's containers.
