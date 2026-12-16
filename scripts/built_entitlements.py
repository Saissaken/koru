#!/usr/bin/env python3
"""Checks the entitlements of the built, signed app against security/entitlements.txt.

privacy-check.py reads what project.yml asks for; this reads what the signature on the built app
actually carries, for the app and every helper inside it, so a build setting or a script that adds
an entitlement can't slip past. Runs on macOS after signing.

Usage: built_entitlements.py <path to Koru.app>
"""
import plistlib
import subprocess
import sys
from pathlib import Path


# Not capabilities: Xcode adds get-task-allow to Debug builds so a debugger can attach (Release
# builds never carry it), and the identifiers only name who signed the code.
NOT_CAPABILITIES = {"com.apple.security.get-task-allow", "com.apple.application-identifier",
                    "com.apple.developer.team-identifier"}


def listed():
    names = set()
    for line in Path("security/entitlements.txt").read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            names.add(line.split()[0])
    return names


def entitlements(binary):
    out = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", str(binary)],
                         capture_output=True, check=False).stdout
    start = out.find(b"<?xml")
    return set(plistlib.loads(out[start:]).keys()) if start >= 0 else set()


def signed_code(app):
    """The app and the executables inside it that carry their own signature."""
    yield app
    seen = set()
    for pattern in ("Contents/Helpers/*", "Contents/XPCServices/*.xpc", "Contents/PlugIns/*.appex",
                    "Contents/Frameworks/*.framework/Versions/*/XPCServices/*.xpc",
                    "Contents/Frameworks/*.framework/Versions/*/*.app"):
        for code in sorted(app.glob(pattern)):
            if code.resolve() not in seen:  # Versions/Current is a link to Versions/B
                seen.add(code.resolve())
                yield code


def main():
    app = Path(sys.argv[1])
    allowed = listed() | NOT_CAPABILITIES
    errors = []
    for code in signed_code(app):
        found = entitlements(code)
        extra = sorted(found - allowed)
        print(f"{code.relative_to(app.parent)}: {len(found)} entitlements")
        for name in extra:
            errors.append(f"{code.name} is signed with {name}, which isn't in security/entitlements.txt.")
    for error in errors:
        print(f"::error::{error} Add it there with the reason, or remove it from the build.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
