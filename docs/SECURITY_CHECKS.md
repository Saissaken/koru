# Security and privacy checks

Koru promises no telemetry, a sandboxed app and nothing leaving the Mac except what you ask
for ([ARCHITECTURE.md](ARCHITECTURE.md#security)). These checks keep that true on every change,
the same way [PERFORMANCE.md](PERFORMANCE.md) keeps the app fast. How to report a vulnerability:
[SECURITY.md](../SECURITY.md).

## What runs, and when

| Check | Tool | Runs | Fails when |
|---|---|---|---|
| Secrets in code and history | gitleaks (`.gitleaks.toml`) | every push and PR, daily | a token, key or password is committed: a PR scans its own commits, main and the daily run all of main's history |
| Privacy and entitlements | `scripts/privacy-check.py` | every push and PR, daily | see below |
| Everything in English | `scripts/english-check.py` | every push and PR, daily | a tracked file has Spanish text (Spanish-only letters, punctuation or words); translations belong in String Catalogs |
| Dependency review | GitHub dependency review | every PR | a dependency added or updated has a known vulnerability (moderate or worse) |
| Dependency updates | Dependabot (`.github/dependabot.yml`) | weekly | opens a PR for new Sparkle and GitHub Actions versions |
| Workflow code | CodeQL `actions` | every push and PR, daily | a workflow can be abused, such as script injection from PR titles |
| Swift code | CodeQL `swift` | Mondays, and on demand | CodeQL finds a security issue in the app's code |
| Signatures | `scripts/sign-adhoc.sh`, `scripts/launch-check.sh` | every Mac build and release | a binary inside the app isn't signed like the app |
| Update trust | `scripts/merge_bot.py` (`UPDATE_TRUST`) | every merge-bot run | a PR changes the update key, the feed or how the signing secret is used: the bot never merges it |

All of it lives in `.github/workflows/security.yml`. Results from CodeQL show under the
repository's Security tab. The daily run matters even when nothing changed: new advisories and
new CodeQL rules apply to old code too.

Performance runs on the same rhythm in `ci.yml`: core benchmarks on every push and PR and daily,
app benchmarks on every PR that changes Mac code and every Monday.

## The privacy check

`scripts/privacy-check.py` reads the code that ships (no tests, no Debug-only files, no
benchmark tool) and `project.yml`, and fails the build when:

1. **The app asks for a new entitlement** that isn't in `security/entitlements.txt`. Each line there
   says why the app needs it. Adding one means adding the reason, in the same PR.
2. **Code contacts a new host** that isn't in `security/allowed-hosts.txt`. Pages you open don't
   count; this is about what Koru contacts by itself (updates, filter lists, search).
3. **A plain `http://` address** appears, other than this Mac or the local network.
4. **An analytics, crash-reporting or ad SDK** is mentioned in code or in a package manifest.
5. **App Transport Security is turned off**, or a device permission (camera, microphone,
   location) has no usage description.
6. **Tracking prevention would turn off** (`NSCrossWebsiteTrackingUsageDescription` in Info.plist
   disables WebKit's tracking prevention on macOS), or update checks would send a system profile
   (`SUEnableSystemProfiling`). See [audits/PRIVACY_AUDIT.md](audits/PRIVACY_AUDIT.md).
7. **A workflow job reads the update signing key** (`SPARKLE_ED_PRIVATE_KEY`) without
   `environment: release`. That environment only runs on main, so a pushed branch can't read it.

It also warns when a package with remote dependencies has no `Package.resolved`.

## Fuzz tests

`Packages/BrowserCore/Tests/BrowserCoreTests/Fuzz/` fuzzes every parser in `BrowserCore` that reads
untrusted input: the remote MCP server's HTTP parser, MCP JSON-RPC, command arguments from agents
and the command line, typed addresses, local-host and same-site checks, HTTPS first, tracking
parameters, download names, keyboard shortcuts, page watches, frame answers, filter lists, cookie
banner rules, files imported from Safari and Chromium browsers, crash reports, release notes and
error pages. Each test checks invariants, not only that nothing crashes: a download name never
holds a `/`, starts with a dot or hides control or bidi characters; an error page has one script;
a request framed two ways is refused; typed text without a scheme only opens http or https.

Inputs come from a seeded generator (SplitMix64), so every run of CI checks the same cases. A
failure says how to run that case again. Inputs a fuzz test found stay as fixed tests in
`FuzzRegressionTests.swift`.

```sh
cd Packages/BrowserCore
swift test --filter Fuzz                                  # 300 cases per parser, as CI runs it
FUZZ_ITERATIONS=100000 swift test --filter Fuzz           # a long run, before a release or after a parser change
FUZZ_SEED=7 FUZZ_ITERATIONS=100000 swift test --filter Fuzz   # other inputs
```

A broken invariant is a bug: fix the parser, add the input to `FuzzRegressionTests.swift`, and
never loosen the invariant to make the test pass.

## Rules for changes

- Never commit a secret. CI secrets live in GitHub (`SPARKLE_ED_PRIVATE_KEY`). If one leaks,
  rotate it first, then remove it from history.
- A new dependency needs a reason in its PR (see `CLAUDE.md`), passes dependency review, and its
  version is pinned.
- A new entitlement or host needs a line, with its reason, in `security/`.
- Agents and the MCP server: loopback only, a token per app, no access to passwords
  ([COMMANDS.md](COMMANDS.md#security)). Changes there get a note in the PR on what an agent can
  newly do.

## Open items

- Turn on **Dependency graph** in Settings › Code security (repository owner). Until then the
  dependency review job reports instead of failing, and Dependabot can't raise security alerts.
- Commit `Package.resolved` for `Packages/BrowserKit`, so Sparkle can't change version
  without a reviewed PR (today `from: "2.6.0"` floats). Then the privacy check fails without one.
- Agent pairing can be started by any local process (AR-14 in
  [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md)).
