#!/usr/bin/env python3
"""Privacy and security rules CI checks on every change. See docs/SECURITY_CHECKS.md.

1. The app asks macOS only for the entitlements listed in security/entitlements.txt.
2. Shipping code only contacts the hosts listed in security/allowed-hosts.txt.
3. No plain http:// address except to this Mac or the local network.
4. No analytics, crash-reporting or ad SDKs.
5. App Transport Security stays on, and every device permission says why it's needed.
6. WebKit's tracking prevention stays on and updates send no system profile.
7. Only jobs in the `release` environment (main only) read the update signing key and the
   Developer ID, and only sign.yml and developer-id.yml use that environment.
8. Bundled third-party code matches its record in security/bundled-code.sha256.

Run: python3 scripts/privacy-check.py [REPOSITORY_ROOT]. The merge bot runs main's copy of this
file on a batch, so a pull request can't loosen the rules it is checked with.
"""
import hashlib
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent
errors: list[str] = []
warnings: list[str] = []


def listed(path: str) -> dict[str, str]:
    """`name  # reason` lines; a reason is required so every entry is justified."""
    entries = {}
    for number, line in enumerate((ROOT / path).read_text().splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        name, _, reason = line.partition("#")
        if not reason.strip():
            errors.append(f"{path}:{number}: '{name.strip()}' needs a reason after #")
        entries[name.strip()] = reason.strip()
    return entries


def shipping_swift_files():
    """Swift that ends up in the release app: no tests, no benchmark tool, no Debug-only files."""
    for path in sorted(list((ROOT / "Packages").rglob("*.swift")) + list((ROOT / "App").rglob("*.swift"))):
        relative = path.relative_to(ROOT).as_posix()
        if "/.build/" in relative or "/Tests/" in relative or "/koru-bench/" in relative:
            continue
        if relative.endswith("Package.swift"):
            continue  # Build-time dependency sources, checked by dependency review.
        text = path.read_text()
        first = next((line.strip() for line in text.splitlines() if line.strip()), "")
        if first == "#if DEBUG":
            continue
        yield relative, text


def code_lines(text: str):
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("//") or stripped.startswith("///"):
            continue
        yield number, line


# 1. Entitlements
project = (ROOT / "project.yml").read_text()
allowed_entitlements = listed("security/entitlements.txt")
requested = set(re.findall(r"^\s+(com\.apple\.[\w.-]+):(?:\s*true)?\s*$", project, re.MULTILINE))
for name in sorted(requested - set(allowed_entitlements)):
    errors.append(f"project.yml asks for {name}, which isn't in security/entitlements.txt. Add it there with the reason, in the same PR.")
for name in sorted(set(allowed_entitlements) - requested):
    warnings.append(f"security/entitlements.txt lists {name}, which project.yml no longer asks for. Remove it.")

# 5. ATS and permission prompts
if "NSAllowsArbitraryLoads" in project:
    errors.append("project.yml turns off App Transport Security (NSAllowsArbitraryLoads).")
for pair in listed("security/usage-descriptions.txt"):
    entitlement, _, key = pair.partition(" ")
    key = key.strip()
    if not key:
        errors.append(f"security/usage-descriptions.txt: '{entitlement}' needs its Info.plist key.")
    elif entitlement in requested and key not in project:
        errors.append(f"project.yml asks for {entitlement} without {key}.")

# 6. Tracking prevention and update privacy (docs/audits/PRIVACY_AUDIT.md, PA-09 and PA-14)
if "NSCrossWebsiteTrackingUsageDescription" in project:
    errors.append("project.yml has NSCrossWebsiteTrackingUsageDescription: on macOS it turns off WebKit's tracking prevention for the whole app.")
if re.search(r"SUEnableSystemProfiling:\s*true", project):
    errors.append("project.yml turns on SUEnableSystemProfiling: update checks would send a profile of this Mac.")

# 2 and 3. Hosts
allowed_hosts = listed("security/allowed-hosts.txt")
local = re.compile(r"^(localhost|127\.0\.0\.1|\[::1\]|[\w-]+\.local|192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+)$")
url = re.compile(r"\b(https?)://([A-Za-z0-9.-]+)")
sources = list(shipping_swift_files()) + [("project.yml", project)]
for relative, text in sources:
    for number, line in code_lines(text):
        for scheme, host in url.findall(line):
            host = host.lower().rstrip(".")
            if local.match(host):
                continue
            if scheme == "http":
                errors.append(f"{relative}:{number}: plain http://{host}. Use https.")
            if not any(host == h or host.endswith("." + h) for h in allowed_hosts):
                errors.append(f"{relative}:{number}: contacts {host}, which isn't in security/allowed-hosts.txt.")

# 4. Tracking SDKs, in code and in dependencies
trackers = re.compile(
    r"\b(firebase|crashlytics|mixpanel|amplitude|segment\.(io|com)|sentry|bugsnag|appcenter|datadog|"
    r"google-analytics|googleanalytics|facebook\.com/tr|flurry|appsflyer|adjust\.com|branch\.io)\b",
    re.IGNORECASE,
)
manifests = [(p.relative_to(ROOT).as_posix(), p.read_text()) for p in ROOT.glob("Packages/*/Package.swift")]
for relative, text in sources + manifests:
    for number, line in code_lines(text):
        match = trackers.search(line)
        if match:
            errors.append(f"{relative}:{number}: mentions {match.group(0)}. Koru has no telemetry (docs/ARCHITECTURE.md).")

# Dependencies are pinned by a lockfile, so a build can't pick up a new release unreviewed.
for manifest in ROOT.glob("Packages/*/Package.swift"):
    if ".package(url:" in manifest.read_text() and not (manifest.parent / "Package.resolved").exists():
        errors.append(f"{manifest.relative_to(ROOT)} has remote dependencies but no Package.resolved next to it.")

# The update signing key lives only in the `release` environment, which runs on main alone. A job
# that names it must use that environment; without it the job would get nothing on GitHub, and
# this keeps anyone from moving the key back to a plain repository secret unnoticed.
SIGNING_SECRETS = ("SPARKLE_ED_PRIVATE_KEY", "DEVELOPER_ID_KEYS")
for workflow in sorted(ROOT.glob(".github/workflows/*.y*ml")):
    relative = workflow.relative_to(ROOT).as_posix()
    # Split into jobs: a job starts at two spaces of indent under `jobs:`.
    jobs = re.split(r"(?m)^  (?=[A-Za-z0-9_-]+:\s*$)", workflow.read_text().split("\njobs:", 1)[-1])
    for job in jobs:
        if any(f"secrets.{name}" in job for name in SIGNING_SECRETS) and not re.search(r"(?m)^    environment:\s*release\s*$", job):
            name = job.split(":", 1)[0].strip()
            errors.append(f"{relative}: job '{name}' reads a signing key outside the `release` environment.")

# Environments are where secrets live: `release` holds the update signing key and the
# Developer ID. Only sign.yml and developer-id.yml may use it, and Pages its own. Anything else, including an expression that could
# turn into `release`, fails.
ALLOWED_ENVIRONMENTS = {("sign.yml", "release"), ("developer-id.yml", "release"), ("pages.yml", "github-pages")}
for workflow in sorted(ROOT.glob(".github/workflows/*.y*ml")):
    lines = workflow.read_text().splitlines()
    for number, line in enumerate(lines, 1):
        match = re.match(r"^\s+environment:\s*(.*?)\s*(#.*)?$", line)
        if not match:
            continue
        value = match.group(1).strip("'\"")
        if not value and number < len(lines):
            name = re.match(r"^\s+name:\s*(.*?)\s*(#.*)?$", lines[number])
            value = name.group(1).strip("'\"") if name else ""
        if (workflow.name, value) not in ALLOWED_ENVIRONMENTS:
            errors.append(f"{workflow.relative_to(ROOT).as_posix()}:{number}: uses the environment '{value}'. "
                          "Only sign.yml and developer-id.yml may use `release` (it holds the signing keys).")
for workflow in sorted(ROOT.glob(".github/workflows/*.y*ml")):
    text = workflow.read_text()
    # They sign whatever they are handed: only the release may call them.
    called = re.search(r"uses:\s*['\"]?\./\.github/workflows/((?:sign|developer-id)\.ya?ml)", text)
    if workflow.name != "release.yml" and called:
        errors.append(f"{workflow.relative_to(ROOT).as_posix()}: calls {called.group(1)}; only release.yml may.")
    if re.search(r"toJSON\(\s*secrets\s*\)|secrets\s*\[", text):
        errors.append(f"{workflow.relative_to(ROOT).as_posix()}: reads secrets by expression; name each secret instead.")

# 8. Bundled third-party code: a change to it shows up as a change to its record, made by the
# script that rebuilds it (scripts/update-autoconsent.sh), so it can't slip in unreviewed.
record = ROOT / "security/bundled-code.sha256"
if record.exists():
    for number, line in enumerate(record.read_text().splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        digest, _, name = line.strip().partition("  ")
        path = ROOT / name
        if not path.is_file():
            errors.append(f"security/bundled-code.sha256:{number}: {name} doesn't exist.")
        elif hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            errors.append(f"{name} doesn't match its SHA-256 in security/bundled-code.sha256. "
                          "Rebuild it with scripts/update-autoconsent.sh, which updates the record.")
else:
    errors.append("security/bundled-code.sha256 is missing.")

for warning in warnings:
    print(f"::warning::{warning}")
for error in errors:
    print(f"::error::{error}")
print(f"Privacy check: {len(errors)} errors, {len(warnings)} warnings, "
      f"{len(requested)} entitlements, {len(allowed_hosts)} allowed hosts, {len(sources)} files.")
sys.exit(1 if errors else 0)
