#!/usr/bin/env python3
"""Privacy and security rules CI checks on every change. See docs/SECURITY_CHECKS.md.

1. The app asks macOS only for the entitlements listed in security/entitlements.txt.
2. Shipping code only contacts the hosts listed in security/allowed-hosts.txt.
3. No plain http:// address except to this Mac or the local network.
4. No analytics, crash-reporting or ad SDKs.
5. App Transport Security stays on, and every device permission says why it's needed.
6. WebKit's tracking prevention stays on and updates send no system profile.
7. Only jobs in the `release` environment (main only) read the update signing key.

Run from the repository root: python3 scripts/privacy-check.py
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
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
for entitlement, key in [
    ("com.apple.security.device.camera", "NSCameraUsageDescription"),
    ("com.apple.security.device.audio-input", "NSMicrophoneUsageDescription"),
    ("com.apple.security.personal-information.location", "NSLocationUsageDescription"),
]:
    if entitlement in requested and key not in project:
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
        warnings.append(f"{manifest.relative_to(ROOT)} has remote dependencies but no Package.resolved next to it.")

# The update signing key lives only in the `release` environment, which runs on main alone. A job
# that names it must use that environment; without it the job would get nothing on GitHub, and
# this keeps anyone from moving the key back to a plain repository secret unnoticed.
SIGNING_SECRETS = ("SPARKLE_ED_PRIVATE_KEY",)
for workflow in sorted(ROOT.glob(".github/workflows/*.y*ml")):
    relative = workflow.relative_to(ROOT).as_posix()
    # Split into jobs: a job starts at two spaces of indent under `jobs:`.
    jobs = re.split(r"(?m)^  (?=[A-Za-z0-9_-]+:\s*$)", workflow.read_text().split("\njobs:", 1)[-1])
    for job in jobs:
        if any(f"secrets.{name}" in job for name in SIGNING_SECRETS) and not re.search(r"(?m)^    environment:\s*release\s*$", job):
            name = job.split(":", 1)[0].strip()
            errors.append(f"{relative}: job '{name}' reads the update signing key outside the `release` environment.")

for warning in warnings:
    print(f"::warning::{warning}")
for error in errors:
    print(f"::error::{error}")
print(f"Privacy check: {len(errors)} errors, {len(warnings)} warnings, "
      f"{len(requested)} entitlements, {len(allowed_hosts)} allowed hosts, {len(sources)} files.")
sys.exit(1 if errors else 0)
