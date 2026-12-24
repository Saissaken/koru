# Security

## Report a vulnerability

Please report vulnerabilities privately, never in public issues: on GitHub, open
[Security › Report a vulnerability](https://github.com/saissaken/koru/security/advisories/new).
Only the maintainers see the report.

- Say what an attacker can do, on which Koru build (Koru › About Koru), and how to reproduce it.
- The fix ships in a nightly first, then in the next stable build. Older builds update themselves.
- Once the fix is out, the advisory is published with credit to you, unless you'd rather not be
  named. Please keep the details private until then (coordinated disclosure).

## Verify a download

Every release's `Koru.zip` comes with `Koru.zip.sigstore.json`, a keyless Sigstore signature that
ties the zip to the release workflow and the commit that built it. To check a download:

```sh
gh attestation verify Koru.zip -R saissaken/koru
# Or with the signature next to it (pip install sigstore):
python -m sigstore verify github --bundle Koru.zip.sigstore.json \
  --repository saissaken/koru --name Release Koru.zip
```

The disk image works the same way: `Koru.dmg` comes with `Koru.dmg.sigstore.json`.

Updates inside the app are checked separately: Sparkle accepts only builds signed with Koru's own
update key.

## Design

The full review, with what's still missing: [docs/SECURITY.md](docs/SECURITY.md).


- Web content runs in WebKit's own sandboxed processes. Engine fixes arrive with macOS updates.
- The app runs with App Sandbox and Hardened Runtime.
- Feature scripts run in isolated content worlds, never in the page's own JavaScript world.
- No telemetry. The app only connects to the sites you open and, when enabled, update and filter-list feeds.

## Sandbox and hardened runtime

Review of 2026-12-16. Every entitlement is listed with its reason in
[security/entitlements.txt](security/entitlements.txt), and CI fails when one is added without it
([docs/SECURITY_CHECKS.md](docs/SECURITY_CHECKS.md)).

| Entitlement or setting | Status | Plan |
|---|---|---|
| App Sandbox | on | keep |
| Hardened Runtime (app and `koru` helper) | on | keep; no JIT, unsigned-memory or dyld exceptions are needed, because web content runs in WebKit's own processes |
| `cs.disable-library-validation` | temporary | needed only because builds have no Team ID; remove with Developer ID signing |
| `temporary-exception.mach-lookup` (Sparkle `-spks`, `-spki`) | required by Sparkle in a sandboxed app | keep, scoped to our bundle ID; recheck on each Sparkle update |
| `network.client` | required | keep |
| `network.server` | MCP server for agents | keep; binds 127.0.0.1 only, off until an agent app is connected, per-app tokens |
| `files.user-selected.read-write`, `files.downloads.read-write` | uploads, export and import, downloads | keep; no broader file access |
| `device.camera`, `device.audio-input`, `personal-information.location` | for sites you allow | keep; each has a usage description and a per-site permission |
| `print` | printing | keep |

Next steps, in order:

1. Developer ID signing and notarization, then drop `disable-library-validation`
   (needs the Apple Developer account).
2. Check in CI that the built app's entitlements match `security/entitlements.txt`
   (`codesign -d --entitlements`), not only `project.yml`.
3. Pin Sparkle with a committed `Package.resolved`.
4. Ask before pairing an agent when the request comes from a process we didn't start (AR-14 in
   [docs/ARCHITECTURE_REVIEW.md](docs/ARCHITECTURE_REVIEW.md)).

## Crash reports

Nothing is sent anywhere unless you choose to.

- The app subscribes to MetricKit (`MXMetricManager`) and saves each crash and hang diagnostic
  as a file in its own container, keeping the last 20.
- What's kept: the app version, macOS version, the exception type and the call stack of our code.
  Page addresses, titles, page content, profile names and file paths are never written.
- ⌘T Show Crash Reports and Settings › Privacy list them. Report a Crash opens a prefilled
  GitHub issue with one report, so you see exactly what is sent before you send it. There is no automatic upload and no server
  of our own.
- Commands: `diagnostics.list`, `diagnostics.share`, `diagnostics.clear`, so agents and the
  command bar can use them like everything else.
