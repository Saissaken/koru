# CI timings

How long CI takes, measured from the Actions API with `scripts/ci_timings.py`. The macOS
runners are the bottleneck (only 5, shared by pull requests and the nightly), so every second
cut from a macOS job is also cut from the wait of the jobs behind it.

Update this file after each change that should move a number: run
`python3 -I scripts/ci_timings.py --runs 200`, paste the tables under "Latest", and add a
row to "History" with the before and after numbers.

## History

| Date | Change | Mac PR job p50 | Mac wait p50 | Release build p50 | Release wait p50 | Linux core tests p50 |
|---|---|---:|---:|---:|---:|---:|
| 2026-12-16 | Baseline (before any speed work) | 315s | 249s | 180s | 510s | 67s |
| 2026-12-16 | PR 86: nightlies arm64 only (stable universal), no dSYM, Linux without container, Mac doesn't wait for Linux | n/a (PR 85 dropped the smoke test the same hour) | n/a | 191s (build 63, universal, an hour of new code later: 289s) | 5 min | 54s |

Release build numbers vary a lot between runs (universal builds 59, 60 and 63 took 154s, 192s
and 289s within 20 minutes), so compare runs close in time. Nightly 67's timing summary:
SwiftCompile 128s, SwiftDriver 22s, asset catalog 17s: compiling Swift is the build.

After PR 103 (incremental nightlies): build 75 built everything in 245s and saved a 188 MB
cache (7s); build 77 restored it (6s), found 25 changed files and still took 185s, with
SwiftCompile at 141s. Release builds compile whole modules, so one changed file recompiles its
whole module and everything that imports it. Next: nightlies compile file by file.

After PR 112 (nightlies compile file by file, from the cached build), build step times:

| Build | Mode | Files changed since cached build | Build step | SwiftCompile |
|---|---|---:|---:|---:|
| 87 | whole-module, cached | 62 | 149s | 109s |
| 88 | file by file, cached | 14 | 98s | 61s |
| 89 | file by file, cached | 43 | 212s | 158s |

File-by-file pays off when a nightly carries few changes. When a change touches a file many
others depend on (a model type, a package manifest), most of the app compiles again either way.

## Where the time goes (baseline)

- **Mac PR job (315s):** smoke test 148s, build 94s, app benchmarks 34s, ad-hoc signing and
  launch 11s, XcodeGen install 7s.
- **Release build (180s):** `xcodebuild` Release 141s (two architectures, arm64 and x86_64),
  launch check 11s, publish 5s.
- **Linux core tests (67s) and benchmarks (75s):** pulling the `swift:6.1` container is 30s of
  each; the build and tests are the rest.
- **Waiting for a runner** is as long as running: the macOS queue, not the build, is most of a
  pull request's time to green.

## Plan

Each item is one small PR, measured before and after.

1. `-showBuildTimingSummary` on every Mac build, to see which targets and phases cost the most;
   `-skipMacroValidation`; no dSYM in releases (never published).
2. Pull requests skip the smoke test and app benchmarks; they run daily on main (PR 85).
3. Linux jobs use the Swift toolchain already on the runner instead of pulling a container.
4. The macOS job doesn't wait for the Linux tests to start.
5. Nightlies reuse the last nightly's build folder and compile only what changed (file times
   are reset so a fresh checkout doesn't look like a change).

## Latest

Measured 2026-12-16 09:37 UTC from 811 successful jobs since 2026-12-16T08:43:22Z.

| Job | Runs | p50 | p90 | Wait for runner p50 | p90 |
|---|---:|---:|---:|---:|---:|
| CI / Build app (macOS) | 20 | 315s | 399s | 249s | 842s |
| Release / build | 2 | 180s | 180s | 510s | 510s |
| CI / Core benchmarks (Linux) | 81 | 75s | 82s | 2s | 20s |
| CI / Core tests (Linux) | 79 | 67s | 74s | 2s | 26s |
| Security / CodeQL (workflows) | 117 | 43s | 47s | 2s | 39s |
| CI / Lint (SwiftLint) | 81 | 17s | 20s | 2s | 30s |
| Security / Secrets in the code and history (gitleaks) | 117 | 16s | 20s | 2s | 34s |
| CI / Duplicated code (jscpd) | 81 | 10s | 18s | 2s | 30s |
| CI / Detect changes | 1 | 7s | 7s | 7s | 7s |
| Security / Dependency review | 54 | 6s | 10s | 2s | 33s |
| Security / Privacy and entitlements | 98 | 6s | 11s | 3s | 41s |
| CI / Detect Mac changes | 80 | 5s | 9s | 2s | 20s |

Slowest steps (p50 of 10 s or more):

| Job | Step | Runs | p50 | p90 |
|---|---|---:|---:|---:|
| CI / Build app (macOS) | Smoke test (runs the real app) | 17 | 148s | 174s |
| CI / Build app (macOS) | Smoke test (runs the real app; reports, doesn't block) | 3 | 141s | 164s |
| Release / build | Build Release | 2 | 141s | 141s |
| CI / Build app (macOS) | Popular extensions (installs them from the Chrome Web Store) | 1 | 112s | 112s |
| CI / Build app (macOS) | Build | 20 | 94s | 133s |
| CI / Build app (macOS) | UX screenshots (every main screen, Light and Dark) | 1 | 91s | 91s |
| CI / Core benchmarks (Linux) | Build koru-bench (release) | 81 | 34s | 43s |
| CI / Build app (macOS) | Benchmarks (runs the real app, compares with benchmarks/app-macos.json) | 20 | 34s | 45s |
| CI / Core tests (Linux) | Test BrowserCore | 79 | 31s | 43s |
| CI / Core tests (Linux) | Initialize containers | 79 | 30s | 34s |
| CI / Core benchmarks (Linux) | Initialize containers | 81 | 30s | 33s |
| Security / CodeQL (workflows) | Run github/codeql-action/analyze@v4 | 117 | 20s | 24s |
| Security / CodeQL (workflows) | Run github/codeql-action/init@v4 | 117 | 14s | 19s |
| CI / Lint (SwiftLint) | Initialize containers | 81 | 11s | 13s |
| CI / Build app (macOS) | Ad-hoc signing and launch (same steps as the release) | 20 | 11s | 11s |
| Release / build | Launch the published zip | 2 | 11s | 11s |
| Security / Secrets in the code and history (gitleaks) | Scan every commit | 117 | 10s | 13s |
