#!/usr/bin/env python3
"""Points the Homebrew cask at one stable build, with the checksum of its zip.

  cask.py CASK BUILD SHA256

The release writes it when a build is promoted to stable, so `brew install` checks the download
instead of taking whatever `releases/latest` serves.
"""
import re
import sys


def update(text, build, sha256):
    if not re.fullmatch(r"[0-9]+", build):
        sys.exit(f"Build must be a number, not {build!r}.")
    if not re.fullmatch(r"[0-9a-f]{64}", sha256):
        sys.exit(f"Not a SHA-256: {sha256!r}.")
    replacements = [
        (r'(?m)^  version .*$', f'  version "{build}"'),
        (r'(?m)^  sha256 .*$', f'  sha256 "{sha256}"'),
        (r'(?m)^  url .*$', '  url "https://github.com/Saissaken/koru/releases/download/v#{version}/Koru.zip"'),
    ]
    for pattern, line in replacements:
        text, count = re.subn(pattern, line, text, count=1)
        if count != 1:
            sys.exit(f"The cask has no line matching {pattern}.")
    return text


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    path, build, sha256 = sys.argv[1:]
    with open(path, encoding="utf-8") as handle:
        new = update(handle.read(), build, sha256.lower())
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(new)
