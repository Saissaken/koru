# Working on this repo

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first.

## Rules

- `BrowserCore` imports only Foundation. Logic goes there, with tests, so it runs on Linux.
- `WebEngine` wraps WebKit. `BrowserUI` is AppKit and SwiftUI. Features never import each other.
- Swift 6 language mode, strict concurrency. UI and WebKit code is `@MainActor`.
- **Everything in English**: code, comments, docs, commits, PR titles and test data. Translations live only in String Catalogs; `scripts/english-check.py` fails CI otherwise.
- UI strings in English through `String(localized:)` / `LocalizedStringKey`; translations come from a String Catalog.
- No new third-party dependency without a reason written in the PR.
- **Everything is a command.** Every action is declared once in `BrowserCore` (`BuiltInCommands.swift`) and runs through `BrowserModel.run(_:)`. The command bar, menus, MCP and the `koru` CLI all use it. Nothing may be reachable only by clicking. See [docs/COMMANDS.md](docs/COMMANDS.md).
- **Release notes in the same PR.** Anything a person would notice gets one line in a new file `changes/<feature>.md` (never edit `RELEASE_NOTES.md` by hand), starting with `New:`, `Improved:` or `Fixed:`. Short and plain: the app shows these lines after an update. Each release moves the lines it ships under its build number by itself; never number them by hand.
- **Docs stay current in the same PR.** New or changed command: its row in `docs/COMMANDS.md` (a test checks). New or changed behavior: `docs/FEATURES.md`. Started, finished or new work: `docs/BACKLOG.md`.
- Features live in `Packages/BrowserKit/Sources/<Name>`, conform to `FeatureKit.BrowserFeature`, and are listed in `App/Features.swift`. Bundled third-party code keeps its license file next to it.

## Merging

- **The merge bot merges.** `.github/workflows/merge-bot.yml` runs after every CI run and every
  15 minutes. It squash-merges every open PR that merges cleanly and whose checks are green on its
  own head (the macOS build too when Mac code changed), oldest first, then starts one release for
  the batch. It doesn't re-test branches on top of main: after each batch it runs CI, the security
  checks and the release on main, and while any of them is red it merges only PRs labeled
  `fix-main`. Nobody has to be awake. Don't merge by hand.
- To keep a PR out: mark it draft or add the `hold` label. A PR that conflicts or fails is
  skipped until its author fixes it (for a conflict: merge main). A draft that is green and
  idle for 30 minutes gets a comment from the bot; a CI run started by hand comments its result
  on the PR. Watch the PR to hear both.
- **Stuck work** (`stuck-work.yml`, every 6 hours): one issue lists PRs open more than two hours,
  failing or conflicting PRs, backlog Now rows still Planned with nobody on them, and how fast
  PRs went from opened to merged in the last 7 days.
- Shared files take lines, not edits: see "Working in parallel" below. `docs/BACKLOG.md`'s Now
  table rows a PR finishes: a line `Now rows: 3, 7` in the PR description, and the merge bot
  marks them Done after the merge.

## Working in parallel

Many changes are built at the same time. Two PRs that add lines at the same spot conflict, and
a conflicting PR waits until someone merges main into it. So new work goes in **files of its
own**, and shared files only get small edits:

- Release notes: `changes/<feature>.md`. Feature docs: `docs/features/<feature>.md`. Command
  rows: `docs/commands/<group>.md`. Never add to `docs/BACKLOG.md`'s Done list (the "Parallel work" check fails it).
- `.github/hotspots.txt` lists the docs many PRs edit; the "Parallel work" check fails a PR that
  grows one past its limit. Code is never split only to avoid conflicts: good structure decides
  where code goes. Label `hotspot-ok` only for a change to the process itself, and say
  why in the PR.
- An area lives in one place. To grow a feature or command area that is still in a shared doc
  past its limit, move the whole section to its own file in the same PR (the shared doc shrinks,
  so the check passes). Never describe one area in two places. `FEATURES.md` and the "All
  commands" table are legacy: they only shrink.
- Don't move or reformat code other open PRs edit, unless that is the whole PR and it merges first.
- One PR per area at a time when you can: before starting, look at the open PRs touching the same
  files and build on top of the area's owner instead of beside it.

## Checks

- `cd Packages/BrowserCore && swift test` (Linux or Mac).
- **Scorecard.** Every area has measured objectives in `scripts/scorecard/objectives.json`, scored
  weekly by `scorecard.yml` ([docs/SCORECARD.md](docs/SCORECARD.md)). Targets move only in a PR of their own.
- **Performance stays measured.** A change to a flow in [docs/PERFORMANCE.md](docs/PERFORMANCE.md)
  keeps its benchmark; a new main flow gets one. CI fails when a flow gets slower than its baseline in
  `benchmarks/`. Update a baseline only in the PR that moves it, and say why.
- **Quality gates.** SwiftLint (`.swiftlint.yml`, strict) and the duplicated-code check (`.jscpd.json`)
  fail the build. Lower a limit when the code allows it; never raise one to fit new code.
- **Security and privacy.** Secret scan, privacy check (`scripts/privacy-check.py`), dependency review and
  CodeQL run on every change and daily ([docs/SECURITY_CHECKS.md](docs/SECURITY_CHECKS.md)). A new entitlement or
  contacted host needs its line, with a reason, in `security/`.
- **Architecture score** (`scripts/architecture_score.py`, every PR): no import across the module
  rules, no TODO without an issue, no new undocumented public type or function, no new file over
  500 lines, BrowserCore coverage and duplication no worse. Baselines in `benchmarks/architecture.json`
  only tighten. Run it locally with `python3 -I scripts/architecture_score.py --base origin/main`.
- **Architecture reviews** every 10 merged PRs or before a stable release:
  [docs/ARCHITECTURE_REVIEW.md](docs/ARCHITECTURE_REVIEW.md).
- CI builds the app on macOS only when `App/`, `Packages/` or `project.yml` change. Keep macOS runs purposeful: each one takes several minutes.
