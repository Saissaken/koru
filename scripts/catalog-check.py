#!/usr/bin/env python3
"""Fails when the String Catalog in the repo doesn't match what the code uses.

CI builds the app with SWIFT_EMIT_LOC_STRINGS=YES, runs `xcstringstool sync` on a copy of the
committed catalog and calls this script with both. Any new, changed or no-longer-used string
fails the build. The synced catalog, with strings the code no longer uses taken out, is then
uploaded as the `string-catalog` artifact: commit it as App/Localizable.xcstrings.
See docs/LOCALIZATION.md.

    python3 -I scripts/catalog-check.py <committed.xcstrings> <synced.xcstrings>

The synced catalog is also printed in the job's log, compressed, for agents that can read logs
but not download artifacts:

    gh api repos/Saissaken/koru/actions/jobs/<job-id>/logs \
      | python3 -I scripts/catalog-check.py --from-log > App/Localizable.xcstrings
"""
import base64
import gzip
import json
import sys

BEGIN, END = "STRING-CATALOG-BEGIN", "STRING-CATALOG-END"


def from_log() -> int:
    """Rebuilds the synced catalog from a CI log on standard input."""
    lines, inside, found = [], False, False
    for line in sys.stdin.read().splitlines():
        # Each log line starts with a timestamp; the payload is the last word of the line.
        word = line.split()[-1] if line.split() else ""
        if word == BEGIN:
            inside, found, lines = True, True, []
        elif word == END:
            inside = False
        elif inside:
            lines.append(word)
    if not found:
        print("No synced catalog in this log.", file=sys.stderr)
        return 1
    payload = "".join(lines)
    sys.stdout.write(gzip.decompress(base64.b64decode(payload)).decode("utf-8"))
    return 0


def load(path: str) -> dict:
    with open(path, encoding="utf-8") as file:
        return json.load(file)


def main() -> int:
    if sys.argv[1:] == ["--from-log"]:
        return from_log()
    before, after = load(sys.argv[1]), load(sys.argv[2])
    old, new = before.get("strings", {}), after.get("strings", {})
    added = sorted(set(new) - set(old))
    removed = sorted(set(old) - set(new))
    stale = sorted(key for key, entry in new.items() if entry.get("extractionState") == "stale")
    changed = sorted(key for key in set(old) & set(new) if old[key] != new[key] and key not in stale)
    if not (added or removed or stale or changed):
        print(f"The String Catalog is up to date ({len(new)} strings).")
        return 0
    for title, keys in (("New", added), ("Removed", removed), ("No longer used", stale), ("Changed", changed)):
        if keys:
            print(f"{title} ({len(keys)}):")
            for key in keys[:40]:
                print(f"  {key!r}")
            if len(keys) > 40:
                print(f"  ... and {len(keys) - 40} more")
    for key in stale:
        del new[key]
    with open(sys.argv[2], "w", encoding="utf-8") as file:
        json.dump(after, file, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
        file.write("\n")
    with open(sys.argv[2], "rb") as file:
        encoded = base64.b64encode(gzip.compress(file.read(), mtime=0)).decode("ascii")
    print(BEGIN)
    for start in range(0, len(encoded), 76):
        print(encoded[start:start + 76])
    print(END)
    print("::error title=String Catalog::App/Localizable.xcstrings is out of date. "
          "Download the string-catalog artifact of this run and commit it (docs/LOCALIZATION.md).")
    return 1


if __name__ == "__main__":
    sys.exit(main())
